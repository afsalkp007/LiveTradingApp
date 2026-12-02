import XCTest
import TradingDomain
@testable import TradingNetworking

final class RemoteKlineLoaderTests: XCTestCase {

    func test_loadKlines_requestsExpectedBinanceEndpoint() async throws {
        let client = HTTPClientStub(result: .success((Data("[]".utf8), makeResponse(statusCode: 200))))
        let sut = RemoteKlineLoader(client: client, maxAttempts: 1)

        _ = try await sut.loadKlines(symbol: "BTCUSDT", interval: .fifteenMinutes, limit: 120)

        XCTAssertEqual(
            client.requestedURLs,
            [URL(string: "https://api.binance.com/api/v3/klines?symbol=BTCUSDT&interval=15m&limit=120")!]
        )
    }

    func test_loadKlines_deliversConnectivityErrorOnClientError() async {
        let client = HTTPClientStub(result: .failure(NSError(domain: "net", code: -1009)))
        let sut = RemoteKlineLoader(client: client, maxAttempts: 1)

        do {
            _ = try await sut.loadKlines(symbol: "BTCUSDT", interval: .oneMinute, limit: 50)
            XCTFail("Expected connectivity error")
        } catch let error as KlineLoadFailure {
            XCTAssertEqual(error, .connectivity)
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
    }

    func test_loadKlines_deliversUnacceptableStatusOnNon200HTTPResponse() async {
        for code in [199, 201, 400, 429, 451, 500] {
            let client = HTTPClientStub(result: .success((Data("[]".utf8), makeResponse(statusCode: code))))
            let sut = RemoteKlineLoader(client: client, maxAttempts: 1)

            do {
                _ = try await sut.loadKlines(symbol: "BTCUSDT", interval: .oneMinute, limit: 50)
                XCTFail("Expected unacceptableStatus(\(code))")
            } catch let error as KlineLoadFailure {
                XCTAssertEqual(error, .unacceptableStatus(code))
            } catch {
                XCTFail("Unexpected error: \(error)")
            }
        }
    }

    func test_loadKlines_deliversInvalidDataOnMalformedJSON() async {
        let invalidPayloads = [
            Data("not json".utf8),
            Data("{\"error\":true}".utf8),
            Data("[[1700000000000, \"bad\"]]".utf8)
        ]

        for payload in invalidPayloads {
            let client = HTTPClientStub(result: .success((payload, makeResponse(statusCode: 200))))
            let sut = RemoteKlineLoader(client: client, maxAttempts: 1)

            do {
                _ = try await sut.loadKlines(symbol: "BTCUSDT", interval: .oneMinute, limit: 50)
                XCTFail("Expected invalidData")
            } catch let error as KlineLoadFailure {
                XCTAssertEqual(error, .invalidData)
            } catch {
                XCTFail("Unexpected error: \(error)")
            }
        }
    }

    func test_loadKlines_mapsValidJSONToSortedCandlesWithOnlyLastCandleOpen() async throws {
        let json = """
        [
          [
            1700000060000,
            "95100.50",
            "95300.00",
            "95050.25",
            "95250.75",
            "12.3456",
            1700000119999,
            "1175000.0",
            100,
            "6.0",
            "570000.0",
            "0"
          ],
          [
            1700000000000,
            "95000.00",
            "95200.00",
            "94900.00",
            "95100.50",
            "8.5",
            1700000059999,
            "808000.0",
            80,
            "4.0",
            "380000.0",
            "0"
          ]
        ]
        """
        let client = HTTPClientStub(result: .success((Data(json.utf8), makeResponse(statusCode: 200))))
        let sut = RemoteKlineLoader(client: client, maxAttempts: 1)

        let candles = try await sut.loadKlines(symbol: "BTCUSDT", interval: .oneMinute, limit: 2)

        XCTAssertEqual(candles.count, 2)
        XCTAssertEqual(candles[0].openTime, Date(timeIntervalSince1970: 1_700_000_000))
        XCTAssertEqual(candles[0].closeTime, Date(timeIntervalSince1970: 1_700_000_059.999))
        XCTAssertEqual(candles[0].open, Decimal(string: "95000.00")!)
        XCTAssertEqual(candles[0].high, Decimal(string: "95200.00")!)
        XCTAssertEqual(candles[0].low, Decimal(string: "94900.00")!)
        XCTAssertEqual(candles[0].close, Decimal(string: "95100.50")!)
        XCTAssertEqual(candles[0].volume, Decimal(string: "8.5")!)
        XCTAssertTrue(candles[0].isClosed)
        XCTAssertEqual(candles[1].openTime, Date(timeIntervalSince1970: 1_700_000_060))
        XCTAssertFalse(candles[1].isClosed)
    }

    func test_loadKlines_retriesTransientConnectivityFailureBeforeReturningData() async throws {
        let candles = Data("[]".utf8)
        let client = HTTPClientStub(results: [
            .failure(NSError(domain: "net", code: -1009)),
            .success((candles, makeResponse(statusCode: 200)))
        ])
        let sut = RemoteKlineLoader(client: client, maxAttempts: 2, retryDelay: { _ in .zero })

        _ = try await sut.loadKlines(symbol: "BTCUSDT", interval: .oneMinute, limit: 50)

        XCTAssertEqual(client.requestedURLs.count, 2)
    }

    func test_loadKlines_retriesRateLimitedResponseBeforeReturningData() async throws {
        let candles = Data("[]".utf8)
        let client = HTTPClientStub(results: [
            .success((Data("[]".utf8), makeResponse(statusCode: 429))),
            .success((candles, makeResponse(statusCode: 200)))
        ])
        let sut = RemoteKlineLoader(client: client, maxAttempts: 2, retryDelay: { _ in .zero })

        _ = try await sut.loadKlines(symbol: "BTCUSDT", interval: .oneMinute, limit: 50)

        XCTAssertEqual(client.requestedURLs.count, 2)
    }

    // MARK: - Helpers

    private func makeResponse(statusCode: Int) -> HTTPURLResponse {
        HTTPURLResponse(
            url: URL(string: "https://api.binance.com")!,
            statusCode: statusCode,
            httpVersion: nil,
            headerFields: nil
        )!
    }
}

private final class HTTPClientStub: HTTPClient, @unchecked Sendable {
    private var results: [Result<(Data, HTTPURLResponse), Error>]
    private(set) var requestedURLs: [URL] = []

    init(result: Result<(Data, HTTPURLResponse), Error>) {
        self.results = [result]
    }

    init(results: [Result<(Data, HTTPURLResponse), Error>]) {
        self.results = results
    }

    func get(from url: URL) async throws -> (Data, HTTPURLResponse) {
        requestedURLs.append(url)
        guard !results.isEmpty else {
            throw NSError(domain: "HTTPClientStub", code: 0)
        }
        return try results.removeFirst().get()
    }
}
