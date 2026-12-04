import Foundation
import TradingLive
import XCTest

enum BinanceStubPayload {
    static func klineResponse(for url: URL, rows: [[Any]]) throws -> (Data, HTTPURLResponse) {
        let data = try JSONSerialization.data(withJSONObject: rows)
        let response = HTTPURLResponse(
            url: url,
            statusCode: 200,
            httpVersion: nil,
            headerFields: nil
        )!
        return (data, response)
    }

    static func klineEventJSON(
        openTimeMs: Int64 = 1_700_000_000_000,
        closeTimeMs: Int64 = 1_700_000_059_999,
        open: String = "95000.00",
        high: String = "110500.00",
        low: String = "94800.00",
        close: String,
        volume: String = "25.00",
        isClosed: Bool = false
    ) -> String {
        """
        {
          "e": "kline",
          "E": 1700000030000,
          "k": {
            "t": \(openTimeMs),
            "T": \(closeTimeMs),
            "o": "\(open)",
            "h": "\(high)",
            "l": "\(low)",
            "c": "\(close)",
            "v": "\(volume)",
            "x": \(isClosed)
          }
        }
        """
    }
}

final class AcceptanceHTTPClientStub: HTTPClient, @unchecked Sendable {
    private let lock = NSLock()
    private var recordedURLs: [URL] = []
    private let handler: @Sendable (URL) async throws -> (Data, HTTPURLResponse)

    var requestedURLs: [URL] {
        lock.withLock { recordedURLs }
    }

    init(handler: @escaping @Sendable (URL) async throws -> (Data, HTTPURLResponse)) {
        self.handler = handler
    }

    func get(from url: URL) async throws -> (Data, HTTPURLResponse) {
        lock.withLock { recordedURLs.append(url) }
        return try await handler(url)
    }
}

final class AcceptanceWebSocketFactoryStub: WebSocketTaskFactory, @unchecked Sendable {
    private let lock = NSLock()
    private var urls: [URL] = []
    private var tasks: [AcceptanceWebSocketTaskStub] = []
    private let onCreate: @Sendable (AcceptanceWebSocketTaskStub) -> Void

    var requestedURLs: [URL] {
        lock.withLock { urls }
    }

    var createdTasks: [AcceptanceWebSocketTaskStub] {
        lock.withLock { tasks }
    }

    init(onCreate: @escaping @Sendable (AcceptanceWebSocketTaskStub) -> Void = { _ in }) {
        self.onCreate = onCreate
    }

    func makeTask(with url: URL) -> WebSocketTasking {
        let task = AcceptanceWebSocketTaskStub()
        lock.withLock {
            urls.append(url)
            tasks.append(task)
        }
        onCreate(task)
        return task
    }
}

final class AcceptanceWebSocketTaskStub: WebSocketTasking, @unchecked Sendable {
    private let lock = NSLock()
    private var queue: [Result<URLSessionWebSocketTask.Message, Error>] = []
    private var pendingContinuation: CheckedContinuation<URLSessionWebSocketTask.Message, Error>?
    private var isCancelled = false

    func resume() {}

    func receive() async throws -> URLSessionWebSocketTask.Message {
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                let immediateResult: Result<URLSessionWebSocketTask.Message, Error>? = lock.withLock {
                    if !queue.isEmpty {
                        return queue.removeFirst()
                    }
                    if isCancelled {
                        return .failure(CancellationError())
                    }
                    pendingContinuation = continuation
                    return nil
                }
                if let immediateResult {
                    continuation.resume(with: immediateResult)
                }
            }
        } onCancel: {
            cancelPendingReceive(with: CancellationError())
        }
    }

    func sendPing() async throws {}

    func sendMessage(_ text: String) {
        enqueue(.success(.string(text)))
    }

    func fail(with error: Error) {
        enqueue(.failure(error))
    }

    func cancel(with closeCode: URLSessionWebSocketTask.CloseCode, reason: Data?) {
        lock.withLock { isCancelled = true }
        cancelPendingReceive(with: CancellationError())
    }

    private func enqueue(_ result: Result<URLSessionWebSocketTask.Message, Error>) {
        let continuation: CheckedContinuation<URLSessionWebSocketTask.Message, Error>? = lock.withLock {
            if let existing = pendingContinuation {
                pendingContinuation = nil
                return existing
            }
            queue.append(result)
            return nil
        }
        continuation?.resume(with: result)
    }

    private func cancelPendingReceive(with error: Error) {
        let continuation: CheckedContinuation<URLSessionWebSocketTask.Message, Error>? = lock.withLock {
            let current = pendingContinuation
            pendingContinuation = nil
            return current
        }
        continuation?.resume(throwing: error)
    }
}

@MainActor
func waitUntil(
    maxAttempts: Int = 200,
    _ condition: () -> Bool
) async {
    for _ in 0..<maxAttempts {
        if condition() { return }
        try? await Task.sleep(for: .milliseconds(10))
    }
}

extension XCTestCase {
    func makeTemporaryStoreURL(prefix: String = "LiveTradingTests") -> URL {
        FileManager.default.temporaryDirectory
            .appendingPathComponent("\(prefix)-\(UUID().uuidString)")
            .appendingPathExtension("sqlite")
    }

    func cleanupStoreFiles(at url: URL) {
        let fm = FileManager.default
        for suffix in ["", "-wal", "-shm"] {
            try? fm.removeItem(atPath: url.path + suffix)
        }
    }
}
