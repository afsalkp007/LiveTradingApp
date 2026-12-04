import XCTest
@testable import TradingLive

final class RetryingKlineLoaderTests: XCTestCase {

    func test_loadKlines_retriesTransientConnectivityAndServerFailuresBeforeSucceeding() async throws {
        let expected = [makeCandle(offsetSeconds: 0, close: 95_000)]
        let clock = ImmediateClock()
        let decoratee = SequencedKlineLoaderStub(results: [
            .failure(KlineLoadFailure.connectivity),
            .failure(KlineLoadFailure.unacceptableStatus(429)),
            .failure(KlineLoadFailure.unacceptableStatus(503)),
            .success(expected)
        ])
        let sut = RetryingKlineLoader(decoratee: decoratee, maxAttempts: 4, clock: clock)

        let loaded = try await sut.loadKlines(symbol: "BTCUSDT", interval: .oneMinute, limit: 50)

        XCTAssertEqual(loaded, expected)
        XCTAssertEqual(decoratee.attemptCount, 4)
        XCTAssertEqual(clock.sleptDurations, [.seconds(1), .seconds(2), .seconds(4)])
    }

    func test_loadKlines_doesNotRetryNonTransientClientOrDataFailures() async {
        for failure in [KlineLoadFailure.invalidRequest, .invalidData, .unacceptableStatus(400)] {
            let decoratee = SequencedKlineLoaderStub(results: [
                .failure(failure),
                .success([])
            ])
            let sut = RetryingKlineLoader(decoratee: decoratee, maxAttempts: 3, retryDelay: { _ in .zero })

            do {
                _ = try await sut.loadKlines(symbol: "BTCUSDT", interval: .oneMinute, limit: 50)
                XCTFail("Expected \(failure)")
            } catch let error as KlineLoadFailure {
                XCTAssertEqual(error, failure)
            } catch {
                XCTFail("Unexpected error: \(error)")
            }

            XCTAssertEqual(decoratee.attemptCount, 1)
        }
    }

    func test_loadKlines_stopsAfterMaxAttempts() async {
        let decoratee = SequencedKlineLoaderStub(results: [
            .failure(KlineLoadFailure.connectivity),
            .failure(KlineLoadFailure.connectivity),
            .success([])
        ])
        let sut = RetryingKlineLoader(decoratee: decoratee, maxAttempts: 2, retryDelay: { _ in .zero })

        do {
            _ = try await sut.loadKlines(symbol: "BTCUSDT", interval: .oneMinute, limit: 50)
            XCTFail("Expected connectivity failure")
        } catch let error as KlineLoadFailure {
            XCTAssertEqual(error, .connectivity)
        } catch {
            XCTFail("Unexpected error: \(error)")
        }

        XCTAssertEqual(decoratee.attemptCount, 2)
    }
}

private final class SequencedKlineLoaderStub: KlineLoader, @unchecked Sendable {
    private let lock = NSLock()
    private var results: [Result<[Candle], Error>]
    private var _attemptCount = 0

    var attemptCount: Int {
        lock.withLock { _attemptCount }
    }

    init(results: [Result<[Candle], Error>]) {
        self.results = results
    }

    func loadKlines(symbol: String, interval: Timeframe, limit: Int) async throws -> [Candle] {
        let next: Result<[Candle], Error> = lock.withLock {
            _attemptCount += 1
            return results.isEmpty ? .failure(KlineLoadFailure.connectivity) : results.removeFirst()
        }
        return try next.get()
    }
}

