import Foundation

/// Pure presentation formatting and balance-validation helpers for the order ticket.
enum TradingOrderPresenter {
    static func estimatedSummary(
        side: TradeSide,
        inputMode: OrderInputMode,
        amount: Decimal,
        livePriceUSD: Decimal
    ) -> String {
        switch (side, inputMode) {
        case (.buy, .usd):
            let quote = OrderQuoteCalculator.fillQuote(side: .buy, quantity: .usd(amount), livePriceUSD: livePriceUSD)
            return TradingStrings.estimatedReceive(TradingFormatters.formatBTC(quote.btcQuantity))
        case (.buy, .btc):
            let estUSD = (amount * livePriceUSD).roundedUSD(mode: .up)
            return TradingStrings.estimatedCost(TradingFormatters.formatUSD(estUSD, includeCode: true))
        case (.sell, .btc):
            let estUSD = (amount * livePriceUSD).roundedUSD(mode: .down)
            return TradingStrings.estimatedReceive(TradingFormatters.formatUSD(estUSD, includeCode: true))
        case (.sell, .usd):
            let quote = OrderQuoteCalculator.fillQuote(side: .sell, quantity: .usd(amount), livePriceUSD: livePriceUSD)
            return TradingStrings.estimatedSell(TradingFormatters.formatBTC(quote.btcQuantity))
        }
    }

    static func validationWarning(
        side: TradeSide,
        inputMode: OrderInputMode,
        amount: Decimal,
        livePriceUSD: Decimal,
        wallet: WalletBalance
    ) -> String? {
        switch (side, inputMode) {
        case (.buy, .usd):
            return amount > wallet.usdBalance ? TradingStrings.validationInsufficientUSD : nil
        case (.buy, .btc):
            return (amount * livePriceUSD).roundedUSD(mode: .up) > wallet.usdBalance
                ? TradingStrings.validationInsufficientUSD
                : nil
        case (.sell, .btc):
            return amount.roundedBTC(mode: .down) > wallet.btcBalance
                ? TradingStrings.validationInsufficientBTC
                : nil
        case (.sell, .usd):
            let quote = OrderQuoteCalculator.fillQuote(side: .sell, quantity: .usd(amount), livePriceUSD: livePriceUSD)
            return quote.btcQuantity > wallet.btcBalance
                ? TradingStrings.validationInsufficientBTC
                : nil
        }
    }

    static func percentageInputText(
        side: TradeSide,
        inputMode: OrderInputMode,
        fraction: Decimal,
        wallet: WalletBalance,
        livePriceUSD: Decimal?
    ) -> String? {
        guard fraction > 0, fraction <= 1 else { return nil }

        switch (side, inputMode) {
        case (.buy, .usd):
            let value = (wallet.usdBalance * fraction).roundedUSD(mode: .down)
            return TradingFormatters.formatInputNumber(value, maxFractionDigits: 2)
        case (.buy, .btc):
            guard let price = livePriceUSD, price > 0 else { return nil }
            let maxBTC = (wallet.usdBalance / price).roundedBTC(mode: .down)
            let value = (maxBTC * fraction).roundedBTC(mode: .down)
            return TradingFormatters.formatInputNumber(value, maxFractionDigits: 8)
        case (.sell, .btc):
            let value = (wallet.btcBalance * fraction).roundedBTC(mode: .down)
            return TradingFormatters.formatInputNumber(value, maxFractionDigits: 8)
        case (.sell, .usd):
            guard let price = livePriceUSD, price > 0 else { return nil }
            let maxUSD = (wallet.btcBalance * price).roundedUSD(mode: .down)
            let value = (maxUSD * fraction).roundedUSD(mode: .down)
            return TradingFormatters.formatInputNumber(value, maxFractionDigits: 2)
        }
    }
}

