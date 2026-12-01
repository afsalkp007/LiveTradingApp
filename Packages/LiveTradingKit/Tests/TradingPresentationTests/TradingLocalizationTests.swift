import XCTest
@testable import TradingPresentation

final class TradingLocalizationTests: XCTestCase {

    func test_localizedStrings_haveKeysAndValuesForAllSupportedLocalizations() {
        assertLocalizedKeyAndValuesExist(in: TradingStrings.bundle, TradingStrings.tableName)
    }

    func test_supportedLocalizations_containsEnglishOnly() {
        XCTAssertEqual(TradingStrings.bundle.localizations, ["en"])
    }

    func test_allTradingStrings_areLocalized() {
        XCTAssertEqual(TradingStrings.terminalNavigationTitle, localized("TERMINAL_NAVIGATION_TITLE"))
        XCTAssertEqual(TradingStrings.marketPairSubtitle, localized("MARKET_PAIR_SUBTITLE"))
        XCTAssertEqual(TradingStrings.accountActionsAccessibility, localized("ACCOUNT_ACTIONS_ACCESSIBILITY"))
        XCTAssertEqual(TradingStrings.actionResetAccount, localized("ACTION_RESET_ACCOUNT"))
        XCTAssertEqual(TradingStrings.actionRefreshMarket, localized("ACTION_REFRESH_MARKET"))

        XCTAssertEqual(TradingStrings.streamStatusLive, localized("STREAM_STATUS_LIVE"))
        XCTAssertEqual(TradingStrings.streamStatusConnecting, localized("STREAM_STATUS_CONNECTING"))
        XCTAssertEqual(TradingStrings.streamStatusReconnecting, localized("STREAM_STATUS_RECONNECTING"))
        XCTAssertEqual(TradingStrings.streamStatusOffline, localized("STREAM_STATUS_OFFLINE"))
        XCTAssertEqual(TradingStrings.connectingBanner, localized("STREAM_BANNER_CONNECTING"))
        XCTAssertEqual(TradingStrings.disconnectedBanner, localized("STREAM_BANNER_DISCONNECTED"))
        XCTAssertEqual(
            TradingStrings.reconnectingBanner(attempt: 2),
            String(format: localized("STREAM_BANNER_RECONNECTING"), locale: Locale(identifier: "en_US"), 2)
        )
        XCTAssertEqual(
            TradingStrings.failedStreamBanner(reason: "timeout"),
            String(format: localized("STREAM_BANNER_FAILED"), locale: Locale(identifier: "en_US"), "timeout")
        )

        XCTAssertEqual(TradingStrings.persistenceUnavailableError, localized("PERSISTENCE_UNAVAILABLE_ERROR"))
        XCTAssertEqual(TradingStrings.persistenceLoadHistoryError, localized("PERSISTENCE_LOAD_HISTORY_ERROR"))
        XCTAssertEqual(TradingStrings.persistenceSaveOrderError, localized("PERSISTENCE_SAVE_ORDER_ERROR"))
        XCTAssertEqual(TradingStrings.persistenceResetError, localized("PERSISTENCE_RESET_ERROR"))
        XCTAssertEqual(TradingStrings.persistenceResetSuccess, localized("PERSISTENCE_RESET_SUCCESS"))

        XCTAssertEqual(
            TradingStrings.chartTimeframeAccessibility("1H"),
            String(format: localized("CHART_TIMEFRAME_ACCESSIBILITY"), locale: Locale(identifier: "en_US"), "1H")
        )
        XCTAssertEqual(TradingStrings.chartLoading, localized("CHART_LOADING"))
        XCTAssertEqual(TradingStrings.chartEmpty, localized("CHART_EMPTY"))
        XCTAssertEqual(TradingStrings.actionRetry, localized("ACTION_RETRY"))
        XCTAssertEqual(TradingStrings.ohlcOpenLabel, localized("OHLC_OPEN_LABEL"))
        XCTAssertEqual(TradingStrings.ohlcHighLabel, localized("OHLC_HIGH_LABEL"))
        XCTAssertEqual(TradingStrings.ohlcLowLabel, localized("OHLC_LOW_LABEL"))
        XCTAssertEqual(TradingStrings.ohlcCloseLabel, localized("OHLC_CLOSE_LABEL"))

        XCTAssertEqual(TradingStrings.historyGenericError, localized("HISTORY_ERROR_GENERIC"))
        XCTAssertEqual(TradingStrings.historyInvalidRequestError, localized("HISTORY_ERROR_INVALID_REQUEST"))
        XCTAssertEqual(TradingStrings.historyConnectivityError, localized("HISTORY_ERROR_CONNECTIVITY"))
        XCTAssertEqual(TradingStrings.historyInvalidDataError, localized("HISTORY_ERROR_INVALID_DATA"))
        XCTAssertEqual(TradingStrings.historyRateLimitError, localized("HISTORY_ERROR_RATE_LIMIT"))
        XCTAssertEqual(TradingStrings.historyRegionRestrictedError, localized("HISTORY_ERROR_REGION_RESTRICTED"))
        XCTAssertEqual(TradingStrings.historyServerUnavailableError, localized("HISTORY_ERROR_SERVER_UNAVAILABLE"))
        XCTAssertEqual(
            TradingStrings.unacceptableStatusError(code: 418),
            String(format: localized("HISTORY_ERROR_HTTP_STATUS"), locale: Locale(identifier: "en_US"), 418)
        )

        XCTAssertEqual(TradingStrings.portfolioTotalValueTitle, localized("PORTFOLIO_TOTAL_VALUE_TITLE"))
        XCTAssertEqual(TradingStrings.walletUSDTitle, localized("WALLET_USD_TITLE"))
        XCTAssertEqual(TradingStrings.walletUSDSubtitle, localized("WALLET_USD_SUBTITLE"))
        XCTAssertEqual(TradingStrings.walletBTCTitle, localized("WALLET_BTC_TITLE"))
        XCTAssertEqual(
            TradingStrings.walletBTCApproxValuation("$1,000.00"),
            String(format: localized("WALLET_BTC_APPROX_VALUATION"), locale: Locale(identifier: "en_US"), "$1,000.00")
        )

        XCTAssertEqual(TradingStrings.orderTicketTitle, localized("ORDER_TICKET_TITLE"))
        XCTAssertEqual(TradingStrings.orderTicketMarketBadge, localized("ORDER_TICKET_MARKET_BADGE"))
        XCTAssertEqual(TradingStrings.orderSideBuyButton, localized("ORDER_SIDE_BUY_BUTTON"))
        XCTAssertEqual(TradingStrings.orderSideSellButton, localized("ORDER_SIDE_SELL_BUTTON"))
        XCTAssertEqual(TradingStrings.orderUnitLabel, localized("ORDER_UNIT_LABEL"))
        XCTAssertEqual(TradingStrings.orderClearAmountAccessibility, localized("ORDER_CLEAR_AMOUNT_ACCESSIBILITY"))
        XCTAssertEqual(TradingStrings.orderPresetMax, localized("ORDER_PRESET_MAX"))
        XCTAssertEqual(
            TradingStrings.orderAmountLabel(unit: "USD"),
            String(format: localized("ORDER_AMOUNT_LABEL"), locale: Locale(identifier: "en_US"), "USD")
        )
        XCTAssertEqual(
            TradingStrings.buyAtPrice("$97,120.00"),
            String(format: localized("ORDER_BUY_AT_PRICE"), locale: Locale(identifier: "en_US"), "$97,120.00")
        )
        XCTAssertEqual(
            TradingStrings.sellAtPrice("$97,120.00"),
            String(format: localized("ORDER_SELL_AT_PRICE"), locale: Locale(identifier: "en_US"), "$97,120.00")
        )
        XCTAssertEqual(
            TradingStrings.estimatedReceive("0.01 BTC"),
            String(format: localized("ORDER_ESTIMATE_RECEIVE"), locale: Locale(identifier: "en_US"), "0.01 BTC")
        )
        XCTAssertEqual(
            TradingStrings.estimatedCost("$1,000.00"),
            String(format: localized("ORDER_ESTIMATE_COST"), locale: Locale(identifier: "en_US"), "$1,000.00")
        )
        XCTAssertEqual(
            TradingStrings.estimatedSell("0.01 BTC"),
            String(format: localized("ORDER_ESTIMATE_SELL"), locale: Locale(identifier: "en_US"), "0.01 BTC")
        )
        XCTAssertEqual(
            TradingStrings.orderFillBought(btc: "0.01 BTC", price: "$97,000.00"),
            String(format: localized("ORDER_FILL_BOUGHT"), locale: Locale(identifier: "en_US"), "0.01 BTC", "$97,000.00")
        )
        XCTAssertEqual(
            TradingStrings.orderFillSold(btc: "0.01 BTC", price: "$97,000.00"),
            String(format: localized("ORDER_FILL_SOLD"), locale: Locale(identifier: "en_US"), "0.01 BTC", "$97,000.00")
        )

        XCTAssertEqual(TradingStrings.validationInsufficientUSD, localized("VALIDATION_INSUFFICIENT_USD"))
        XCTAssertEqual(TradingStrings.validationInsufficientBTC, localized("VALIDATION_INSUFFICIENT_BTC"))
        XCTAssertEqual(TradingStrings.engineInvalidAmountError, localized("ENGINE_ERROR_INVALID_AMOUNT"))
        XCTAssertEqual(TradingStrings.engineInvalidPriceError, localized("ENGINE_ERROR_INVALID_PRICE"))
        XCTAssertEqual(TradingStrings.engineAmountTooSmallError, localized("ENGINE_ERROR_AMOUNT_TOO_SMALL"))
        XCTAssertEqual(TradingStrings.engineInsufficientUSDError, localized("ENGINE_ERROR_INSUFFICIENT_USD"))
        XCTAssertEqual(TradingStrings.engineInsufficientBTCError, localized("ENGINE_ERROR_INSUFFICIENT_BTC"))
        XCTAssertEqual(TradingStrings.orderLivePriceUnavailableError, localized("ORDER_ERROR_LIVE_PRICE_UNAVAILABLE"))

        XCTAssertEqual(TradingStrings.ledgerTitle, localized("LEDGER_TITLE"))
        XCTAssertEqual(TradingStrings.ledgerEmptyTitle, localized("LEDGER_EMPTY_TITLE"))
        XCTAssertEqual(TradingStrings.ledgerEmptySubtitle, localized("LEDGER_EMPTY_SUBTITLE"))
        XCTAssertEqual(TradingStrings.ledgerSideBuy, localized("LEDGER_SIDE_BUY"))
        XCTAssertEqual(TradingStrings.ledgerSideSell, localized("LEDGER_SIDE_SELL"))
        XCTAssertEqual(
            TradingStrings.ledgerAtPrice("$97,000.00"),
            String(format: localized("LEDGER_AT_PRICE"), locale: Locale(identifier: "en_US"), "$97,000.00")
        )

        XCTAssertEqual(TradingStrings.resetDialogTitle, localized("RESET_DIALOG_TITLE"))
        XCTAssertEqual(TradingStrings.resetDialogConfirm, localized("RESET_DIALOG_CONFIRM"))
        XCTAssertEqual(TradingStrings.resetDialogCancel, localized("RESET_DIALOG_CANCEL"))
        XCTAssertEqual(TradingStrings.resetDialogMessage, localized("RESET_DIALOG_MESSAGE"))
    }

    // MARK: - Helpers

    private func localized(_ key: String, file: StaticString = #filePath, line: UInt = #line) -> String {
        let value = TradingStrings.bundle.localizedString(forKey: key, value: nil, table: TradingStrings.tableName)
        if value == key {
            XCTFail("Missing localized string for key: \(key) in table: \(TradingStrings.tableName)", file: file, line: line)
        }
        return value
    }
}
