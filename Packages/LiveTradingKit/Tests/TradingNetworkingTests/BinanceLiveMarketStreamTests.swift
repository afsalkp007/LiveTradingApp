import XCTest
import TradingDomain
@testable import TradingNetworking

final class BinanceLiveMarketStreamTests: XCTestCase {

    func test_streamKlines_connectsToLowercaseStreamURLAndEmitsTicks() async throws {
        let payload = """
        {
          "e": "kline",
          "E": 1700000010000,
          "s": "BTCUSDT",
          "k": {
            "t": 1700000000000,
            "T": 1700000059999,
            "s": "BTCUSDT",
            "i": "1m",
            "o": "95000.00",
            "c": "95123.45",
            "h": "95200.00",
            "l": "94950.00",
            "v": "4.25",
            "x": false
          }
        }
        """
        let socket = WebSocketTaskStub(script: [
            .message(.string(payload)),
            .failure(WebSocketEndStubError())
        ])
        let factory = WebSocketFactoryStub(sockets: [socket])
        let sut = BinanceLiveMarketStream(
            socketFactory: factory,
            reconnectDelay: { _ in .nanoseconds(0) },
            maxReconnectAttempts: 0
        )

        var events: [MarketStreamEvent] = []
        for await event in sut.streamKlines(symbol: "BTCUSDT", interval: .oneMinute) {
            events.append(event)
            if case .tick = event { break }
        }

        XCTAssertEqual(
            factory.requestedURLs,
            [URL(string: "wss://stream.binance.com:9443/ws/btcusdt@kline_1m")!]
        )
        XCTAssertEqual(events.first, .stateChanged(.connecting))
        XCTAssertTrue(events.contains(.stateChanged(.connected)))

        guard case .tick(let tick)? = events.last else {
            return XCTFail("Expected tick event, got \(events)")
        }
        XCTAssertEqual(tick.price, Decimal(string: "95123.45")!)
        XCTAssertEqual(tick.candle.open, Decimal(string: "95000.00")!)
        XCTAssertFalse(tick.candle.isClosed)
    }

    func test_streamKlines_reconnectsAfterDropAndDeliversSubsequentTick() async throws {
        let firstPayload = makeKlinePayload(close: "95000.00", eventTimeMs: 1700000001000)
        let secondPayload = makeKlinePayload(close: "95500.50", eventTimeMs: 1700000002000)

        let firstSocket = WebSocketTaskStub(script: [
            .message(.string(firstPayload)),
            .failure(NSError(domain: "ws", code: 57))
        ])
        let secondSocket = WebSocketTaskStub(script: [
            .message(.string(secondPayload))
        ])

        let factory = WebSocketFactoryStub(sockets: [firstSocket, secondSocket])
        let sut = BinanceLiveMarketStream(
            socketFactory: factory,
            reconnectDelay: { _ in .nanoseconds(0) },
            maxReconnectAttempts: 2
        )

        var events: [MarketStreamEvent] = []
        for await event in sut.streamKlines(symbol: "BTCUSDT", interval: .fiveMinutes) {
            events.append(event)
            if events.filter({ if case .tick = $0 { return true }; return false }).count == 2 {
                break
            }
        }

        XCTAssertTrue(events.contains(.stateChanged(.reconnecting(attempt: 1))))
        let tickPrices = events.compactMap { event -> Decimal? in
            if case .tick(let tick) = event { return tick.price }
            return nil
        }
        XCTAssertEqual(tickPrices, [Decimal(string: "95000.00")!, Decimal(string: "95500.50")!])
    }

    func test_streamKlines_ignoresMalformedMessagesWithoutDroppingConnection() async {
        let validPayload = makeKlinePayload(close: "96000.00", eventTimeMs: 1700000003000)
        let socket = WebSocketTaskStub(script: [
            .message(.string("{\"result\":null}")),
            .message(.string(validPayload))
        ])
        let factory = WebSocketFactoryStub(sockets: [socket])
        let sut = BinanceLiveMarketStream(
            socketFactory: factory,
            reconnectDelay: { _ in .nanoseconds(0) },
            maxReconnectAttempts: 0
        )

        var receivedTick: MarketTick?
        for await event in sut.streamKlines(symbol: "BTCUSDT", interval: .oneHour) {
            if case .tick(let tick) = event {
                receivedTick = tick
                break
            }
        }

        XCTAssertEqual(receivedTick?.price, Decimal(string: "96000.00")!)
    }

    func test_streamKlines_reconnectsWhenSocketStallsWithoutMessages() async {
        let quietSocket = WebSocketTaskStub(script: [])
        let recoveredPayload = makeKlinePayload(close: "96250.00", eventTimeMs: 1700000004000)
        let recoveredSocket = WebSocketTaskStub(script: [
            .message(.string(recoveredPayload))
        ])

        let factory = WebSocketFactoryStub(sockets: [quietSocket, recoveredSocket])
        let sut = BinanceLiveMarketStream(
            socketFactory: factory,
            reconnectDelay: { _ in .nanoseconds(0) },
            maxReconnectAttempts: 1,
            stallTimeout: .milliseconds(30)
        )

        var events: [MarketStreamEvent] = []
        for await event in sut.streamKlines(symbol: "BTCUSDT", interval: .oneMinute) {
            events.append(event)
            if case .tick = event { break }
        }

        XCTAssertTrue(events.contains(.stateChanged(.reconnecting(attempt: 1))))
        XCTAssertTrue(quietSocket.wasCancelled)
        guard case .tick(let tick)? = events.last else {
            return XCTFail("Expected tick after stall recovery, got \(events)")
        }
        XCTAssertEqual(tick.price, Decimal(string: "96250.00")!)
    }

    func test_streamKlines_cancelsActiveSocketWhenConsumerEnds() async {
        let socket = WebSocketTaskStub(script: [])
        let factory = WebSocketFactoryStub(sockets: [socket])
        let sut = BinanceLiveMarketStream(socketFactory: factory)

        let consumer = Task {
            for await _ in sut.streamKlines(symbol: "BTCUSDT", interval: .oneMinute) {}
        }
        await waitUntil { !factory.requestedURLs.isEmpty }

        consumer.cancel()
        await waitUntil { socket.wasCancelled }

        XCTAssertTrue(socket.wasCancelled)
    }

    // MARK: - Helpers

    private func makeKlinePayload(close: String, eventTimeMs: Int64) -> String {
        """
        {
          "e": "kline",
          "E": \(eventTimeMs),
          "s": "BTCUSDT",
          "k": {
            "t": 1700000000000,
            "T": 1700000059999,
            "s": "BTCUSDT",
            "i": "1m",
            "o": "94900.00",
            "c": "\(close)",
            "h": "96100.00",
            "l": "94800.00",
            "v": "10.0",
            "x": false
          }
        }
        """
    }

    private func waitUntil(_ condition: () -> Bool) async {
        for _ in 0..<50 {
            if condition() { return }
            try? await Task.sleep(for: .milliseconds(10))
        }
        XCTFail("Condition was not met in time.")
    }
}

private struct WebSocketEndStubError: Error {}

private final class WebSocketFactoryStub: WebSocketTaskFactory, @unchecked Sendable {
    private let lock = NSLock()
    private var sockets: [WebSocketTaskStub]
    private var _requestedURLs: [URL] = []

    var requestedURLs: [URL] {
        lock.withLock { _requestedURLs }
    }

    init(sockets: [WebSocketTaskStub]) {
        self.sockets = sockets
    }

    func makeTask(with url: URL) -> WebSocketTasking {
        lock.withLock {
            _requestedURLs.append(url)
            if sockets.isEmpty {
                return WebSocketTaskStub(script: [.failure(WebSocketEndStubError())])
            }
            return sockets.removeFirst()
        }
    }
}

private final class WebSocketTaskStub: WebSocketTasking, @unchecked Sendable {
    enum Step {
        case message(URLSessionWebSocketTask.Message)
        case failure(Error)
    }

    private let lock = NSLock()
    private var script: [Step]
    private(set) var resumed = false
    private(set) var cancelled = false

    var wasCancelled: Bool {
        lock.withLock { cancelled }
    }

    init(script: [Step]) {
        self.script = script
    }

    func resume() {
        lock.withLock { resumed = true }
    }

    func receive() async throws -> URLSessionWebSocketTask.Message {
        let next: Step? = lock.withLock {
            guard !script.isEmpty else { return nil }
            return script.removeFirst()
        }
        switch next {
        case .message(let msg): return msg
        case .failure(let error): throw error
        case nil:
            try await Task.sleep(for: .seconds(60))
            throw CancellationError()
        }
    }

    func sendPing() async throws {}

    func cancel(with closeCode: URLSessionWebSocketTask.CloseCode, reason: Data?) {
        lock.withLock { cancelled = true }
    }
}

