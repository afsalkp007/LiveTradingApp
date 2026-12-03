import Foundation
import TradingDomain
import TradingNetworking
import XCTest

final class TradingAPIEndToEndTests: XCTestCase {

    func test_endToEndBinanceRESTKlines_deliversValidChronologicalCandles() async throws {
        let candles = try await loadLiveKlines(symbol: "BTCUSDT", interval: .oneMinute, limit: 10)

        XCTAssertEqual(candles.count, 10)

        for (index, candle) in candles.enumerated() {
            XCTAssertGreaterThan(candle.open, 0)
            XCTAssertGreaterThan(candle.high, 0)
            XCTAssertGreaterThan(candle.low, 0)
            XCTAssertGreaterThan(candle.close, 0)
            XCTAssertGreaterThanOrEqual(candle.volume, 0)
            XCTAssertLessThanOrEqual(candle.low, candle.open)
            XCTAssertLessThanOrEqual(candle.low, candle.close)
            XCTAssertGreaterThanOrEqual(candle.high, candle.open)
            XCTAssertGreaterThanOrEqual(candle.high, candle.close)
            XCTAssertLessThan(candle.openTime, candle.closeTime)

            if index > 0 {
                XCTAssertGreaterThan(candle.openTime, candles[index - 1].openTime)
            }
            if index < candles.count - 1 {
                XCTAssertTrue(candle.isClosed, "Expected historical candle at index \(index) to be closed")
            }
        }
    }

    func test_endToEndBinanceWebSocketStream_connectsAndDeliversLiveMarketTick() async throws {
        let session = URLSession(configuration: .ephemeral)
        defer { session.invalidateAndCancel() }

        let factory = URLSessionWebSocketFactory(session: session)
        let stream = BinanceLiveMarketStream(
            socketFactory: factory,
            maxReconnectAttempts: 0,
            stallTimeout: .seconds(15)
        )
        trackForMemoryLeaks(factory)
        trackForMemoryLeaks(stream)

        let outcome = await collectFirstLiveTick(from: stream, timeout: .seconds(15))
        // Allow detached stream runner task to finish unwinding its cancelled WebSocket before leak checks.
        try? await Task.sleep(for: .milliseconds(50))

        switch outcome {
        case .tick(let states, let tick):
            XCTAssertEqual(states.first, .connecting)
            XCTAssertTrue(states.contains(.connected), "Expected .connected state before tick, got \(states)")
            XCTAssertGreaterThan(tick.price, 0)
            XCTAssertEqual(tick.price, tick.candle.close)
            XCTAssertLessThanOrEqual(tick.candle.low, tick.candle.close)
            XCTAssertGreaterThanOrEqual(tick.candle.high, tick.candle.close)

        case .failed(let message):
            XCTFail("Expected live Binance WebSocket tick, but failed: \(message)")

        case .timedOut(let states):
            XCTFail("Timed out waiting for live Binance WebSocket tick. Observed states: \(states)")
        }
    }

    // MARK: - Helpers

    private func loadLiveKlines(
        symbol: String,
        interval: Timeframe,
        limit: Int,
        file: StaticString = #filePath,
        line: UInt = #line
    ) async throws -> [Candle] {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 15
        configuration.timeoutIntervalForResource = 20
        let session = URLSession(configuration: configuration)
        defer { session.invalidateAndCancel() }

        let client = URLSessionHTTPClient(session: session)
        let loader = RemoteKlineLoader(client: client, maxAttempts: 1)
        trackForMemoryLeaks(client, file: file, line: line)
        trackForMemoryLeaks(loader, file: file, line: line)

        return try await loader.loadKlines(symbol: symbol, interval: interval, limit: limit)
    }

    private func collectFirstLiveTick(
        from stream: BinanceLiveMarketStream,
        timeout: Duration
    ) async -> StreamOutcome {
        await withTaskGroup(of: StreamOutcome.self) { group in
            group.addTask {
                var observedStates: [StreamConnectionState] = []
                for await event in stream.streamKlines(symbol: "BTCUSDT", interval: .oneMinute) {
                    switch event {
                    case .stateChanged(let state):
                        observedStates.append(state)
                        if case .failed(let reason) = state {
                            return .failed(reason)
                        }
                    case .tick(let tick):
                        return .tick(observedStates, tick)
                    }
                }
                return .failed("Stream ended before delivering a tick. States: \(observedStates)")
            }

            group.addTask {
                try? await Task.sleep(for: timeout)
                return .timedOut([])
            }

            let first = await group.next() ?? .timedOut([])
            group.cancelAll()
            return first
        }
    }

    private func trackForMemoryLeaks(
        _ instance: AnyObject,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        addTeardownBlock { [weak instance] in
            XCTAssertNil(
                instance,
                "Instance should have been deallocated. Potential memory leak.",
                file: file,
                line: line
            )
        }
    }

    private enum StreamOutcome: Sendable {
        case tick([StreamConnectionState], MarketTick)
        case failed(String)
        case timedOut([StreamConnectionState])
    }
}
