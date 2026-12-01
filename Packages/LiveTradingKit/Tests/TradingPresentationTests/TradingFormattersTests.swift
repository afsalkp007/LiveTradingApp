import XCTest
import TradingDomain
@testable import TradingPresentation

final class TradingFormattersTests: XCTestCase {

    func test_formatUSD_formatsCurrencyWithTwoFractionDigitsAndOptionalUSDCode() {
        XCTAssertEqual(TradingFormatters.formatUSD(10_000), "$10,000.00")
        XCTAssertEqual(TradingFormatters.formatUSD(Decimal(string: "95420.5")!, includeCode: true), "$95,420.50 USD")
    }

    func test_formatBTC_preservesSatoshiPrecisionWithSymbol() {
        XCTAssertEqual(TradingFormatters.formatBTC(0), "0.0000 BTC")
        XCTAssertEqual(TradingFormatters.formatBTC(Decimal(string: "0.025")!), "0.0250 BTC")
        XCTAssertEqual(TradingFormatters.formatBTC(Decimal(string: "0.10479968")!), "0.10479968 BTC")
    }

    func test_formatSignedUSDAndPercent() {
        XCTAssertEqual(TradingFormatters.formatSignedUSD(1_250), "+$1,250.00")
        XCTAssertEqual(TradingFormatters.formatSignedUSD(-420.5), "-$420.50")
        XCTAssertEqual(TradingFormatters.formatSignedPercent(12.5), "+12.50%")
        XCTAssertEqual(TradingFormatters.formatSignedPercent(-4.2), "-4.20%")
    }
}

