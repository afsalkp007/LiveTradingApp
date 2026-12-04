import Foundation

/// Pure domain calculations for market order fills and preset sizing.
enum OrderQuoteCalculator {
    struct FillQuote: Equatable, Sendable {
        let btcQuantity: Decimal
        let usdTotal: Decimal
    }

    static func fillQuote(
        side: TradeSide,
        quantity: OrderQuantity,
        livePriceUSD: Decimal
    ) -> FillQuote {
        switch (side, quantity) {
        case (.buy, .usd(let requestedUSD)):
            let btcQty = (requestedUSD / livePriceUSD).roundedBTC(mode: .down)
            let computedUSD = (btcQty * livePriceUSD).roundedUSD(mode: .plain)
            return FillQuote(btcQuantity: btcQty, usdTotal: min(requestedUSD, computedUSD))

        case (.buy, .btc(let requestedBTC)):
            let btcQty = requestedBTC.roundedBTC(mode: .down)
            let usdCost = (btcQty * livePriceUSD).roundedUSD(mode: .up)
            return FillQuote(btcQuantity: btcQty, usdTotal: usdCost)

        case (.sell, .btc(let requestedBTC)):
            let btcQty = requestedBTC.roundedBTC(mode: .down)
            let usdProceeds = (btcQty * livePriceUSD).roundedUSD(mode: .down)
            return FillQuote(btcQuantity: btcQty, usdTotal: usdProceeds)

        case (.sell, .usd(let targetUSD)):
            let btcQty = (targetUSD / livePriceUSD).roundedBTC(mode: .plain)
            let usdProceeds = (btcQty * livePriceUSD).roundedUSD(mode: .plain)
            return FillQuote(btcQuantity: btcQty, usdTotal: usdProceeds)
        }
    }
}

