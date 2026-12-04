import Foundation

/// Failures while loading historical candlesticks from the public market-data API.
public enum KlineLoadFailure: Error, Equatable, Sendable {
    case invalidRequest
    case connectivity
    case invalidData
    case unacceptableStatus(Int)
}

/// Loads historical candlestick data via REST.
public protocol KlineLoader: Sendable {
    func loadKlines(symbol: String, interval: Timeframe, limit: Int) async throws -> [Candle]
}

/// Streams real-time candlestick and price ticks over WebSocket.
public protocol LiveMarketStream: Sendable {
    func streamKlines(symbol: String, interval: Timeframe) -> AsyncStream<MarketStreamEvent>
}

/// Local persistence boundary for wallet balances and executed trade ledger.
public protocol TradingStore: Sendable {
    func loadAccountState() async throws -> TradingAccountState?
    func saveTradeExecution(wallet: WalletBalance, trade: ExecutedTrade) async throws
    func resetAccount(initialWallet: WalletBalance) async throws
}

/// Paper-trading order execution and account lifecycle boundary.
public protocol TradingEngine: Sendable {
    func loadState() async throws -> TradingAccountState
    func executeOrder(
        side: TradeSide,
        quantity: OrderQuantity,
        livePriceUSD: Decimal
    ) async throws -> TradeExecutionResult
    func resetAccount() async throws -> TradingAccountState
}

