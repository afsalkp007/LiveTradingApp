import Foundation

/// Centralized localized strings for the BTC/USD paper trading experience.
public enum TradingStrings {
    public static let tableName = "Trading"
    public static let bundle: Bundle = resolveResourceBundle()

    private final class BundleToken {}

    private static func resolveResourceBundle() -> Bundle {
        let bundleName = "LiveTradingKit_TradingPresentation"
        let tokenBundle = Bundle(for: BundleToken.self)

        var searchRoots: [URL] = [
            Bundle.main.resourceURL,
            Bundle.main.bundleURL,
            tokenBundle.resourceURL,
            tokenBundle.bundleURL,
            tokenBundle.bundleURL.deletingLastPathComponent(),
            tokenBundle.bundleURL.deletingLastPathComponent().deletingLastPathComponent()
        ].compactMap { $0 }

        if let testBundlePath = ProcessInfo.processInfo.environment["XCTestBundlePath"] {
            let testURL = URL(fileURLWithPath: testBundlePath)
            searchRoots.insert(testURL, at: 0)
            searchRoots.insert(testURL.deletingLastPathComponent(), at: 1)
        }

        searchRoots.append(contentsOf: Bundle.allBundles.map(\.bundleURL))
        searchRoots.append(contentsOf: Bundle.allBundles.compactMap(\.resourceURL))

        for root in searchRoots {
            let candidateURL = root.appendingPathComponent("\(bundleName).bundle")
            if let bundle = Bundle(url: candidateURL) {
                return bundle
            }
        }

        return Bundle.module
    }

    // MARK: - Navigation & Header

    public static var terminalNavigationTitle: String { localized("TERMINAL_NAVIGATION_TITLE") }
    public static var marketPairSubtitle: String { localized("MARKET_PAIR_SUBTITLE") }
    public static var accountActionsAccessibility: String { localized("ACCOUNT_ACTIONS_ACCESSIBILITY") }
    public static var actionResetAccount: String { localized("ACTION_RESET_ACCOUNT") }
    public static var actionRefreshMarket: String { localized("ACTION_REFRESH_MARKET") }

    // MARK: - Connection Status

    public static var streamStatusLive: String { localized("STREAM_STATUS_LIVE") }
    public static var streamStatusConnecting: String { localized("STREAM_STATUS_CONNECTING") }
    public static var streamStatusReconnecting: String { localized("STREAM_STATUS_RECONNECTING") }
    public static var streamStatusOffline: String { localized("STREAM_STATUS_OFFLINE") }

    public static var connectingBanner: String { localized("STREAM_BANNER_CONNECTING") }
    public static var disconnectedBanner: String { localized("STREAM_BANNER_DISCONNECTED") }

    public static func reconnectingBanner(attempt: Int) -> String {
        format("STREAM_BANNER_RECONNECTING", attempt)
    }

    public static func failedStreamBanner(reason: String) -> String {
        format("STREAM_BANNER_FAILED", reason)
    }

    // MARK: - Persistence

    public static var persistenceUnavailableError: String { localized("PERSISTENCE_UNAVAILABLE_ERROR") }
    public static var persistenceLoadHistoryError: String { localized("PERSISTENCE_LOAD_HISTORY_ERROR") }
    public static var persistenceSaveOrderError: String { localized("PERSISTENCE_SAVE_ORDER_ERROR") }
    public static var persistenceResetError: String { localized("PERSISTENCE_RESET_ERROR") }
    public static var persistenceResetSuccess: String { localized("PERSISTENCE_RESET_SUCCESS") }

    // MARK: - Chart

    public static func chartTimeframeAccessibility(_ title: String) -> String {
        format("CHART_TIMEFRAME_ACCESSIBILITY", title)
    }

    public static var chartLoading: String { localized("CHART_LOADING") }
    public static var chartEmpty: String { localized("CHART_EMPTY") }
    public static var actionRetry: String { localized("ACTION_RETRY") }
    public static var ohlcOpenLabel: String { localized("OHLC_OPEN_LABEL") }
    public static var ohlcHighLabel: String { localized("OHLC_HIGH_LABEL") }
    public static var ohlcLowLabel: String { localized("OHLC_LOW_LABEL") }
    public static var ohlcCloseLabel: String { localized("OHLC_CLOSE_LABEL") }

    // MARK: - History Errors

    public static var historyGenericError: String { localized("HISTORY_ERROR_GENERIC") }
    public static var historyInvalidRequestError: String { localized("HISTORY_ERROR_INVALID_REQUEST") }
    public static var historyConnectivityError: String { localized("HISTORY_ERROR_CONNECTIVITY") }
    public static var historyInvalidDataError: String { localized("HISTORY_ERROR_INVALID_DATA") }
    public static var historyRateLimitError: String { localized("HISTORY_ERROR_RATE_LIMIT") }
    public static var historyRegionRestrictedError: String { localized("HISTORY_ERROR_REGION_RESTRICTED") }
    public static var historyServerUnavailableError: String { localized("HISTORY_ERROR_SERVER_UNAVAILABLE") }

    public static func unacceptableStatusError(code: Int) -> String {
        format("HISTORY_ERROR_HTTP_STATUS", code)
    }

    // MARK: - Portfolio & Wallets

    public static var portfolioTotalValueTitle: String { localized("PORTFOLIO_TOTAL_VALUE_TITLE") }
    public static var walletUSDTitle: String { localized("WALLET_USD_TITLE") }
    public static var walletUSDSubtitle: String { localized("WALLET_USD_SUBTITLE") }
    public static var walletBTCTitle: String { localized("WALLET_BTC_TITLE") }

    public static func walletBTCApproxValuation(_ formattedUSD: String) -> String {
        format("WALLET_BTC_APPROX_VALUATION", formattedUSD)
    }

    // MARK: - Order Ticket

    public static var orderTicketTitle: String { localized("ORDER_TICKET_TITLE") }
    public static var orderTicketMarketBadge: String { localized("ORDER_TICKET_MARKET_BADGE") }
    public static var orderSideBuyButton: String { localized("ORDER_SIDE_BUY_BUTTON") }
    public static var orderSideSellButton: String { localized("ORDER_SIDE_SELL_BUTTON") }
    public static var orderUnitLabel: String { localized("ORDER_UNIT_LABEL") }
    public static var orderClearAmountAccessibility: String { localized("ORDER_CLEAR_AMOUNT_ACCESSIBILITY") }
    public static var orderPresetMax: String { localized("ORDER_PRESET_MAX") }

    public static func orderAmountLabel(unit: String) -> String {
        format("ORDER_AMOUNT_LABEL", unit)
    }

    public static func buyAtPrice(_ formattedPrice: String) -> String {
        format("ORDER_BUY_AT_PRICE", formattedPrice)
    }

    public static func sellAtPrice(_ formattedPrice: String) -> String {
        format("ORDER_SELL_AT_PRICE", formattedPrice)
    }

    public static func estimatedReceive(_ value: String) -> String {
        format("ORDER_ESTIMATE_RECEIVE", value)
    }

    public static func estimatedCost(_ value: String) -> String {
        format("ORDER_ESTIMATE_COST", value)
    }

    public static func estimatedSell(_ value: String) -> String {
        format("ORDER_ESTIMATE_SELL", value)
    }

    public static func orderFillBought(btc: String, price: String) -> String {
        format("ORDER_FILL_BOUGHT", btc, price)
    }

    public static func orderFillSold(btc: String, price: String) -> String {
        format("ORDER_FILL_SOLD", btc, price)
    }

    // MARK: - Order Validation & Engine Errors

    public static var validationInsufficientUSD: String { localized("VALIDATION_INSUFFICIENT_USD") }
    public static var validationInsufficientBTC: String { localized("VALIDATION_INSUFFICIENT_BTC") }
    public static var engineInvalidAmountError: String { localized("ENGINE_ERROR_INVALID_AMOUNT") }
    public static var engineInvalidPriceError: String { localized("ENGINE_ERROR_INVALID_PRICE") }
    public static var engineAmountTooSmallError: String { localized("ENGINE_ERROR_AMOUNT_TOO_SMALL") }
    public static var engineInsufficientUSDError: String { localized("ENGINE_ERROR_INSUFFICIENT_USD") }
    public static var engineInsufficientBTCError: String { localized("ENGINE_ERROR_INSUFFICIENT_BTC") }
    public static var orderLivePriceUnavailableError: String { localized("ORDER_ERROR_LIVE_PRICE_UNAVAILABLE") }

    // MARK: - Trade Ledger

    public static var ledgerTitle: String { localized("LEDGER_TITLE") }
    public static var ledgerEmptyTitle: String { localized("LEDGER_EMPTY_TITLE") }
    public static var ledgerEmptySubtitle: String { localized("LEDGER_EMPTY_SUBTITLE") }
    public static var ledgerSideBuy: String { localized("LEDGER_SIDE_BUY") }
    public static var ledgerSideSell: String { localized("LEDGER_SIDE_SELL") }

    public static func ledgerAtPrice(_ formattedPrice: String) -> String {
        format("LEDGER_AT_PRICE", formattedPrice)
    }

    // MARK: - Reset Dialog

    public static var resetDialogTitle: String { localized("RESET_DIALOG_TITLE") }
    public static var resetDialogConfirm: String { localized("RESET_DIALOG_CONFIRM") }
    public static var resetDialogCancel: String { localized("RESET_DIALOG_CANCEL") }
    public static var resetDialogMessage: String { localized("RESET_DIALOG_MESSAGE") }

    // MARK: - Helpers

    private static func localized(_ key: String) -> String {
        NSLocalizedString(key, tableName: tableName, bundle: bundle, comment: "")
    }

    private static func format(_ key: String, _ arguments: CVarArg...) -> String {
        String(format: localized(key), locale: Locale(identifier: "en_US"), arguments: arguments)
    }
}
