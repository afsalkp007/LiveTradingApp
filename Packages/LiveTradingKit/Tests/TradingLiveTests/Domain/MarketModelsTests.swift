import XCTest
@testable import TradingLive

final class MarketModelsTests: XCTestCase {

    func test_timeframeIDsAndDisplayTitlesMatchExpectedLabels() {
        XCTAssertEqual(Timeframe.allCases.map(\.id), ["1m", "5m", "15m", "1h", "4h", "1d"])
        XCTAssertEqual(Timeframe.allCases.map(\.displayTitle), ["1m", "5m", "15m", "1H", "4H", "1D"])
    }

    func test_candleIDMatchesOpenTime() {
        let openTime = Date(timeIntervalSince1970: 1_700_000_000)
        let candle = Candle(
            openTime: openTime,
            closeTime: openTime.addingTimeInterval(59),
            open: 95_000,
            high: 96_000,
            low: 94_000,
            close: 95_500,
            volume: 10,
            isClosed: true
        )

        XCTAssertEqual(candle.id, openTime)
    }

    func test_streamConnectionState_isLiveOnlyWhenConnected() {
        XCTAssertFalse(StreamConnectionState.disconnected.isLive)
        XCTAssertFalse(StreamConnectionState.connecting.isLive)
        XCTAssertTrue(StreamConnectionState.connected.isLive)
        XCTAssertFalse(StreamConnectionState.reconnecting(attempt: 1).isLive)
        XCTAssertFalse(StreamConnectionState.failed("error").isLive)
    }
}

