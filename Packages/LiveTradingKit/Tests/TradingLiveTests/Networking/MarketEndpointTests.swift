import XCTest
@testable import TradingLive

final class MarketEndpointTests: XCTestCase {

    func test_klinesEndpointURL_withDefaultBaseURL() {
        let baseURL = URL(string: "https://api.binance.com")!

        let received = MarketEndpoint.klines(symbol: "btcusdt", interval: .fifteenMinutes, limit: 120)
            .url(baseURL: baseURL)

        XCTAssertEqual(received.scheme, "https")
        XCTAssertEqual(received.host, "api.binance.com")
        XCTAssertEqual(received.path, "/api/v3/klines")
        XCTAssertEqual(
            received.query,
            "symbol=BTCUSDT&interval=15m&limit=120"
        )
    }

    func test_klinesEndpointURL_preservesPathPrefixAndPortWithoutDoubleSlashes() {
        let baseURL = URL(string: "http://localhost:8080/proxy/")!

        let received = MarketEndpoint.klines(symbol: "BTCUSDT", interval: .oneDay, limit: 50)
            .url(baseURL: baseURL)

        XCTAssertEqual(
            received.absoluteString,
            "http://localhost:8080/proxy/api/v3/klines?symbol=BTCUSDT&interval=1d&limit=50"
        )
    }

    func test_liveKlineStreamEndpointURL_lowercasesSymbolWithIntervalSuffix() {
        let baseURL = URL(string: "wss://stream.binance.com:9443/ws")!

        let received = MarketEndpoint.liveKlineStream(symbol: "BTCUSDT", interval: .oneHour)
            .url(baseURL: baseURL)

        XCTAssertEqual(
            received,
            URL(string: "wss://stream.binance.com:9443/ws/btcusdt@kline_1h")!
        )
    }
}

