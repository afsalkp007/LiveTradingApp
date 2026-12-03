import Foundation

/// Dual-wallet balance for the simulated BTC/USD account.
public struct WalletBalance: Equatable, Sendable, Codable {
    public static let initial = WalletBalance(usdBalance: 10_000, btcBalance: 0)

    public let usdBalance: Decimal
    public let btcBalance: Decimal

    public init(usdBalance: Decimal, btcBalance: Decimal) {
        self.usdBalance = usdBalance
        self.btcBalance = btcBalance
    }
}

/// Market order direction.
public enum TradeSide: String, Codable, Equatable, Sendable {
    case buy
    case sell
}

/// Order sizing expressed in either quote currency (USD) or base asset (BTC).
public enum OrderQuantity: Equatable, Sendable {
    case usd(Decimal)
    case btc(Decimal)
}

/// Immutable record of an executed offline market trade.
public struct ExecutedTrade: Identifiable, Equatable, Sendable, Codable {
    public let id: UUID
    public let side: TradeSide
    public let btcQuantity: Decimal
    public let executionPriceUSD: Decimal
    public let usdTotal: Decimal
    public let executedAt: Date

    public init(
        id: UUID,
        side: TradeSide,
        btcQuantity: Decimal,
        executionPriceUSD: Decimal,
        usdTotal: Decimal,
        executedAt: Date
    ) {
        self.id = id
        self.side = side
        self.btcQuantity = btcQuantity
        self.executionPriceUSD = executionPriceUSD
        self.usdTotal = usdTotal
        self.executedAt = executedAt
    }
}

/// Full persisted paper-trading account snapshot.
public struct TradingAccountState: Equatable, Sendable {
    public let wallet: WalletBalance
    public let trades: [ExecutedTrade]

    public init(wallet: WalletBalance, trades: [ExecutedTrade]) {
        self.wallet = wallet
        self.trades = trades
    }
}

/// Result returned after executing and persisting a market order.
public struct TradeExecutionResult: Equatable, Sendable {
    public let wallet: WalletBalance
    public let trade: ExecutedTrade

    public init(wallet: WalletBalance, trade: ExecutedTrade) {
        self.wallet = wallet
        self.trade = trade
    }
}

/// Real-time valuation of the paper portfolio at the current live market price.
public struct PortfolioSummary: Equatable, Sendable {
    public let usdBalance: Decimal
    public let btcBalance: Decimal
    public let btcValuationUSD: Decimal
    public let totalValueUSD: Decimal
    public let netPnLUSD: Decimal
    public let netPnLPercent: Decimal

    public init(
        usdBalance: Decimal,
        btcBalance: Decimal,
        btcValuationUSD: Decimal,
        totalValueUSD: Decimal,
        netPnLUSD: Decimal,
        netPnLPercent: Decimal
    ) {
        self.usdBalance = usdBalance
        self.btcBalance = btcBalance
        self.btcValuationUSD = btcValuationUSD
        self.totalValueUSD = totalValueUSD
        self.netPnLUSD = netPnLUSD
        self.netPnLPercent = netPnLPercent
    }
}

/// Domain validation errors raised by `PaperTradingEngine`.
public enum TradingEngineError: Error, Equatable, Sendable {
    case invalidOrderAmount
    case invalidMarketPrice
    case orderAmountTooSmall
    case insufficientUSDBalance
    case insufficientBTCBalance
}

