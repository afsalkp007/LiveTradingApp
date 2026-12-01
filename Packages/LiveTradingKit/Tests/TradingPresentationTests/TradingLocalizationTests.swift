import XCTest
@testable import TradingPresentation

final class TradingLocalizationTests: XCTestCase {

    func test_localizedStrings_haveKeysAndValuesForAllSupportedLocalizations() {
        assertLocalizedKeyAndValuesExist(in: TradingStrings.bundle, TradingStrings.tableName)
    }

    func test_supportedLocalizations_containsEnglishOnly() {
        XCTAssertEqual(TradingStrings.bundle.localizations, ["en"])
    }

    func test_formattedLocalizedStrings_substituteArgumentsProperly() {
        XCTAssertEqual(
            TradingStrings.reconnectingBanner(attempt: 2),
            "Live feed interrupted. Reconnecting (attempt 2)… Orders paused until live price resumes."
        )
        XCTAssertEqual(
            TradingStrings.unacceptableStatusError(code: 418),
            "Historical BTC/USD candles could not be loaded (HTTP 418)."
        )
        XCTAssertEqual(
            TradingStrings.buyAtPrice("$97,120.00"),
            "Buy BTC @ $97,120.00"
        )
    }
}

