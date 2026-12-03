import Foundation
import TradingDomain

/// Minimal interface over `URLSessionWebSocketTask` for deterministic testing.
public protocol WebSocketTasking: Sendable {
    func resume()
    func receive() async throws -> URLSessionWebSocketTask.Message
    func sendPing() async throws
    func cancel(with closeCode: URLSessionWebSocketTask.CloseCode, reason: Data?)
}

/// Creates WebSocket tasks for a given stream URL.
public protocol WebSocketTaskFactory: Sendable {
    func makeTask(with url: URL) -> WebSocketTasking
}

public final class URLSessionWebSocketFactory: WebSocketTaskFactory {
    private let session: URLSession

    public init(session: URLSession = .shared) {
        self.session = session
    }

    public func makeTask(with url: URL) -> WebSocketTasking {
        URLSessionWebSocketTaskAdapter(task: session.webSocketTask(with: url))
    }
}

private final class URLSessionWebSocketTaskAdapter: WebSocketTasking, @unchecked Sendable {
    private let task: URLSessionWebSocketTask

    init(task: URLSessionWebSocketTask) {
        self.task = task
    }

    func resume() {
        task.resume()
    }

    func receive() async throws -> URLSessionWebSocketTask.Message {
        try await task.receive()
    }

    func sendPing() async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            task.sendPing { error in
                if let error {
                    continuation.resume(throwing: error)
                } else {
                    continuation.resume()
                }
            }
        }
    }

    func cancel(with closeCode: URLSessionWebSocketTask.CloseCode, reason: Data?) {
        task.cancel(with: closeCode, reason: reason)
    }
}

/// Decodes Binance WebSocket kline payloads into `MarketTick`.
public enum BinanceWebSocketKlineMapper {
    private struct Envelope: Decodable {
        let eventType: String
        let eventTimeMs: Int64
        let kline: KlinePayload

        enum CodingKeys: String, CodingKey {
            case eventType = "e"
            case eventTimeMs = "E"
            case kline = "k"
        }
    }

    private struct KlinePayload: Decodable {
        let openTimeMs: Int64
        let closeTimeMs: Int64
        let open: String
        let close: String
        let high: String
        let low: String
        let volume: String
        let isClosed: Bool

        enum CodingKeys: String, CodingKey {
            case openTimeMs = "t"
            case closeTimeMs = "T"
            case open = "o"
            case close = "c"
            case high = "h"
            case low = "l"
            case volume = "v"
            case isClosed = "x"
        }
    }

    public static func map(_ message: URLSessionWebSocketTask.Message) -> MarketTick? {
        let data: Data
        switch message {
        case .string(let text):
            data = Data(text.utf8)
        case .data(let rawData):
            data = rawData
        @unknown default:
            return nil
        }

        guard let envelope = try? JSONDecoder().decode(Envelope.self, from: data),
              envelope.eventType == "kline",
              let open = Decimal(string: envelope.kline.open),
              let high = Decimal(string: envelope.kline.high),
              let low = Decimal(string: envelope.kline.low),
              let close = Decimal(string: envelope.kline.close),
              let volume = Decimal(string: envelope.kline.volume)
        else {
            return nil
        }

        let candle = Candle(
            openTime: Date(timeIntervalSince1970: TimeInterval(envelope.kline.openTimeMs) / 1_000),
            closeTime: Date(timeIntervalSince1970: TimeInterval(envelope.kline.closeTimeMs) / 1_000),
            open: open,
            high: high,
            low: low,
            close: close,
            volume: volume,
            isClosed: envelope.kline.isClosed
        )

        return MarketTick(
            price: close,
            candle: candle,
            receivedAt: Date(timeIntervalSince1970: TimeInterval(envelope.eventTimeMs) / 1_000)
        )
    }
}

/// Real-time Binance WebSocket market stream with automatic exponential-backoff reconnection.
public final class BinanceLiveMarketStream: LiveMarketStream {
    private let socketFactory: WebSocketTaskFactory
    private let baseStreamURL: URL
    private let reconnectDelay: @Sendable (Int) -> Duration
    private let maxReconnectAttempts: Int?
    private let stallTimeout: Duration

    public init(
        socketFactory: WebSocketTaskFactory = URLSessionWebSocketFactory(),
        baseStreamURL: URL = URL(string: "wss://stream.binance.com:9443/ws")!,
        reconnectDelay: @escaping @Sendable (Int) -> Duration = { attempt in
            let seconds = min(30, Int(pow(2.0, Double(max(0, attempt - 1)))))
            return .seconds(seconds)
        },
        maxReconnectAttempts: Int? = nil,
        stallTimeout: Duration = .seconds(15)
    ) {
        self.socketFactory = socketFactory
        self.baseStreamURL = baseStreamURL
        self.reconnectDelay = reconnectDelay
        self.maxReconnectAttempts = maxReconnectAttempts
        self.stallTimeout = stallTimeout
    }

    public func streamKlines(symbol: String, interval: Timeframe) -> AsyncStream<MarketStreamEvent> {
        let streamName = "\(symbol.lowercased())@kline_\(interval.rawValue)"
        let url = baseStreamURL.appendingPathComponent(streamName)

        let socketFactory = self.socketFactory
        let reconnectDelay = self.reconnectDelay
        let maxReconnectAttempts = self.maxReconnectAttempts
        let stallTimeout = self.stallTimeout

        return AsyncStream { continuation in
            let activeSocket = ActiveSocketBox()
            let runner = Task {
                var attempt = 0

                while !Task.isCancelled {
                    if attempt == 0 {
                        continuation.yield(.stateChanged(.connecting))
                    } else {
                        continuation.yield(.stateChanged(.reconnecting(attempt: attempt)))
                    }

                    let task = socketFactory.makeTask(with: url)
                    guard activeSocket.set(task) else { break }
                    task.resume()

                    do {
                        var announcedConnected = false
                        while !Task.isCancelled {
                            let message = try await Self.receiveMessage(from: task, timeout: stallTimeout)
                            if !announcedConnected {
                                announcedConnected = true
                                attempt = 0
                                continuation.yield(.stateChanged(.connected))
                            }
                            if let tick = BinanceWebSocketKlineMapper.map(message) {
                                continuation.yield(.tick(tick))
                            }
                        }
                        task.cancel(with: .normalClosure, reason: nil)
                        activeSocket.clear()
                    } catch {
                        task.cancel(with: .goingAway, reason: nil)
                        activeSocket.clear()
                        if Task.isCancelled { break }

                        attempt += 1
                        if let maxReconnectAttempts, attempt > maxReconnectAttempts {
                            continuation.yield(.stateChanged(.failed(error.localizedDescription)))
                            break
                        }
                        continuation.yield(.stateChanged(.reconnecting(attempt: attempt)))
                        let delay = reconnectDelay(attempt)
                        if delay > .zero {
                            try? await Task.sleep(for: delay)
                        }
                    }
                }

                continuation.yield(.stateChanged(.disconnected))
                continuation.finish()
            }

            continuation.onTermination = { _ in
                activeSocket.cancel()
                runner.cancel()
            }
        }
    }

    /// Waits for the next socket message, or throws `StreamStall` when the feed goes quiet.
    private static func receiveMessage(from task: WebSocketTasking, timeout: Duration) async throws -> URLSessionWebSocketTask.Message {
        try await withThrowingTaskGroup(of: ReceiveRace.self) { group in
            group.addTask {
                do {
                    let message = try await task.receive()
                    switch message {
                    case .string(let text):
                        return .text(text)
                    case .data(let data):
                        return .bytes(data)
                    @unknown default:
                        return .ignored
                    }
                } catch is CancellationError {
                    return .cancelled
                }
            }
            group.addTask {
                try? await Task.sleep(for: timeout)
                if Task.isCancelled { return .cancelled }
                return .stalled
            }

            defer { group.cancelAll() }

            while let race = try await group.next() {
                switch race {
                case .text(let text):
                    return .string(text)
                case .bytes(let data):
                    return .data(data)
                case .ignored:
                    return .string("")
                case .stalled:
                    throw StreamStall()
                case .cancelled:
                    continue
                }
            }

            throw CancellationError()
        }
    }
}

private struct StreamStall: Error {}

/// Owns the currently connected socket so stream cancellation can interrupt a pending receive.
private final class ActiveSocketBox: @unchecked Sendable {
    private let lock = NSLock()
    private var task: WebSocketTasking?
    private var isCancelled = false

    @discardableResult
    func set(_ task: WebSocketTasking) -> Bool {
        let alreadyCancelled = lock.withLock {
            if isCancelled { return true }
            self.task = task
            return false
        }
        if alreadyCancelled {
            task.cancel(with: .goingAway, reason: nil)
            return false
        }
        return true
    }

    func clear() {
        lock.withLock { task = nil }
    }

    func cancel() {
        let activeTask: WebSocketTasking? = lock.withLock {
            isCancelled = true
            let current = task
            task = nil
            return current
        }
        activeTask?.cancel(with: .goingAway, reason: nil)
    }
}

private enum ReceiveRace: Sendable {
    case text(String)
    case bytes(Data)
    case ignored
    case stalled
    case cancelled
}

