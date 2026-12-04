import Foundation
@testable import TradingLive

final class KlineLoaderStub: KlineLoader, @unchecked Sendable {
    private let result: Result<[Candle], Error>
    private(set) var requestedTimeframes: [Timeframe] = []

    init(result: Result<[Candle], Error>) {
        self.result = result
    }

    func loadKlines(symbol: String, interval: Timeframe, limit: Int) async throws -> [Candle] {
        requestedTimeframes.append(interval)
        return try result.get()
    }
}

actor ControlledKlineLoader: KlineLoader {
    private var continuations: [Timeframe: CheckedContinuation<[Candle], Error>] = [:]

    var pendingLoadCount: Int { continuations.count }

    func loadKlines(symbol: String, interval: Timeframe, limit: Int) async throws -> [Candle] {
        try await withCheckedThrowingContinuation { continuation in
            continuations[interval] = continuation
        }
    }

    func resume(timeframe: Timeframe, with candles: [Candle]) {
        continuations.removeValue(forKey: timeframe)?.resume(returning: candles)
    }
}

final class LiveMarketStreamStub: LiveMarketStream, @unchecked Sendable {
    private var continuation: AsyncStream<MarketStreamEvent>.Continuation?
    private(set) var streamedTimeframes: [Timeframe] = []

    func streamKlines(symbol: String, interval: Timeframe) -> AsyncStream<MarketStreamEvent> {
        streamedTimeframes.append(interval)
        return AsyncStream { continuation in
            self.continuation = continuation
        }
    }

    func send(_ event: MarketStreamEvent) {
        continuation?.yield(event)
    }
}

actor InMemoryTradingStoreStub: TradingStore {
    private var state: TradingAccountState?

    func loadAccountState() async throws -> TradingAccountState? { state }

    func saveTradeExecution(wallet: WalletBalance, trade: ExecutedTrade) async throws {
        let existing = state?.trades ?? []
        state = TradingAccountState(wallet: wallet, trades: [trade] + existing)
    }

    func resetAccount(initialWallet: WalletBalance) async throws {
        state = TradingAccountState(wallet: initialWallet, trades: [])
    }
}

actor FailingTradingStoreStub: TradingStore {
    struct StubError: Error {}

    private var failLoad = false
    private var failSave = false
    private var failReset = false

    func setFailLoad(_ value: Bool) { failLoad = value }
    func setFailSave(_ value: Bool) { failSave = value }
    func setFailReset(_ value: Bool) { failReset = value }

    func loadAccountState() async throws -> TradingAccountState? {
        if failLoad { throw StubError() }
        return nil
    }

    func saveTradeExecution(wallet: WalletBalance, trade: ExecutedTrade) async throws {
        if failSave { throw StubError() }
    }

    func resetAccount(initialWallet: WalletBalance) async throws {
        if failReset { throw StubError() }
    }
}

actor TradingEngineStub: TradingEngine {
    struct ExecutionRequest: Equatable, Sendable {
        let side: TradeSide
        let quantity: OrderQuantity
        let livePriceUSD: Decimal
    }

    private let stateToLoad: TradingAccountState
    private let executionResult: TradeExecutionResult
    private let resetState: TradingAccountState
    private(set) var executedRequests: [ExecutionRequest] = []
    private(set) var resetCount = 0

    init(
        stateToLoad: TradingAccountState = TradingAccountState(wallet: .initial, trades: []),
        executionResult: TradeExecutionResult,
        resetState: TradingAccountState = TradingAccountState(wallet: .initial, trades: [])
    ) {
        self.stateToLoad = stateToLoad
        self.executionResult = executionResult
        self.resetState = resetState
    }

    func loadState() async throws -> TradingAccountState { stateToLoad }

    func executeOrder(
        side: TradeSide,
        quantity: OrderQuantity,
        livePriceUSD: Decimal
    ) async throws -> TradeExecutionResult {
        executedRequests.append(ExecutionRequest(side: side, quantity: quantity, livePriceUSD: livePriceUSD))
        return executionResult
    }

    func resetAccount() async throws -> TradingAccountState {
        resetCount += 1
        return resetState
    }
}

