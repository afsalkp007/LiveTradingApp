import Foundation

/// Thread-safe offline trading engine for simulated BTC/USD market orders.
public actor PaperTradingEngine {
    private let store: TradingStore
    private let initialWallet: WalletBalance
    private let now: @Sendable () -> Date
    private var cachedState: TradingAccountState?

    public init(
        store: TradingStore,
        initialWallet: WalletBalance = .initial,
        now: @escaping @Sendable () -> Date = { Date() }
    ) {
        self.store = store
        self.initialWallet = initialWallet
        self.now = now
    }

    /// Loads persisted wallet & newest-first trade ledger, or durably seeds defaults on first launch.
    public func loadState() async throws -> TradingAccountState {
        if let stored = try await store.loadAccountState() {
            let sortedTrades = stored.trades.sorted { $0.executedAt > $1.executedAt }
            let state = TradingAccountState(wallet: stored.wallet, trades: sortedTrades)
            cachedState = state
            return state
        }
        // A first launch must establish a real on-device account, rather than only
        // presenting an in-memory default that disappears when the app restarts.
        try await store.resetAccount(initialWallet: initialWallet)
        let fresh = TradingAccountState(wallet: initialWallet, trades: [])
        cachedState = fresh
        return fresh
    }

    /// Executes an offline market order at `livePriceUSD` and persists the resulting balance and trade.
    public func executeOrder(
        side: TradeSide,
        quantity: OrderQuantity,
        livePriceUSD: Decimal
    ) async throws -> TradeExecutionResult {
        guard livePriceUSD > 0 else {
            throw TradingEngineError.invalidMarketPrice
        }

        let currentState: TradingAccountState
        if let cachedState {
            currentState = cachedState
        } else {
            currentState = try await loadState()
        }

        let (updatedWallet, btcQty, usdTotal) = try computeFill(
            side: side,
            quantity: quantity,
            livePriceUSD: livePriceUSD,
            wallet: currentState.wallet
        )

        let trade = ExecutedTrade(
            id: UUID(),
            side: side,
            btcQuantity: btcQty,
            executionPriceUSD: livePriceUSD,
            usdTotal: usdTotal,
            executedAt: now()
        )

        try await store.saveTradeExecution(wallet: updatedWallet, trade: trade)
        cachedState = TradingAccountState(
            wallet: updatedWallet,
            trades: [trade] + currentState.trades
        )

        return TradeExecutionResult(wallet: updatedWallet, trade: trade)
    }

    /// Restores the paper account to its initial balance and clears persisted trade history.
    public func resetAccount() async throws -> TradingAccountState {
        try await store.resetAccount(initialWallet: initialWallet)
        let fresh = TradingAccountState(wallet: initialWallet, trades: [])
        cachedState = fresh
        return fresh
    }

    /// Pure calculation of portfolio valuation and P&L relative to `$10,000 USD` starting capital.
    public static func portfolioSummary(
        for wallet: WalletBalance,
        livePriceUSD: Decimal?,
        startingCapitalUSD: Decimal = WalletBalance.initial.usdBalance
    ) -> PortfolioSummary {
        let price = (livePriceUSD ?? 0) > 0 ? (livePriceUSD ?? 0) : 0
        let btcValuation = (wallet.btcBalance * price).roundedUSD(mode: .plain)
        let totalValue = (wallet.usdBalance + btcValuation).roundedUSD(mode: .plain)
        let netPnL = (totalValue - startingCapitalUSD).roundedUSD(mode: .plain)
        let netPnLPercent: Decimal
        if startingCapitalUSD > 0 {
            netPnLPercent = ((netPnL / startingCapitalUSD) * 100).rounded(scale: 2, mode: .plain)
        } else {
            netPnLPercent = 0
        }

        return PortfolioSummary(
            usdBalance: wallet.usdBalance,
            btcBalance: wallet.btcBalance,
            btcValuationUSD: btcValuation,
            totalValueUSD: totalValue,
            netPnLUSD: netPnL,
            netPnLPercent: netPnLPercent
        )
    }

    // MARK: - Private Order Math

    private func computeFill(
        side: TradeSide,
        quantity: OrderQuantity,
        livePriceUSD: Decimal,
        wallet: WalletBalance
    ) throws -> (wallet: WalletBalance, btcQty: Decimal, usdTotal: Decimal) {
        switch (side, quantity) {
        case (.buy, .usd(let requestedUSD)):
            guard requestedUSD > 0 else { throw TradingEngineError.invalidOrderAmount }
            guard requestedUSD <= wallet.usdBalance else { throw TradingEngineError.insufficientUSDBalance }

            let btcQty = (requestedUSD / livePriceUSD).roundedBTC(mode: .down)
            guard btcQty > 0 else { throw TradingEngineError.orderAmountTooSmall }

            let computedUSD = (btcQty * livePriceUSD).roundedUSD(mode: .plain)
            let usdSpent = min(requestedUSD, computedUSD)
            guard usdSpent > 0 else { throw TradingEngineError.orderAmountTooSmall }

            let nextWallet = WalletBalance(
                usdBalance: (wallet.usdBalance - usdSpent).roundedUSD(mode: .plain),
                btcBalance: (wallet.btcBalance + btcQty).roundedBTC(mode: .plain)
            )
            return (nextWallet, btcQty, usdSpent)

        case (.buy, .btc(let requestedBTC)):
            guard requestedBTC > 0 else { throw TradingEngineError.invalidOrderAmount }
            let btcQty = requestedBTC.roundedBTC(mode: .down)
            guard btcQty > 0 else { throw TradingEngineError.orderAmountTooSmall }

            let usdCost = (btcQty * livePriceUSD).roundedUSD(mode: .up)
            guard usdCost > 0 else { throw TradingEngineError.orderAmountTooSmall }
            guard usdCost <= wallet.usdBalance else { throw TradingEngineError.insufficientUSDBalance }

            let nextWallet = WalletBalance(
                usdBalance: (wallet.usdBalance - usdCost).roundedUSD(mode: .plain),
                btcBalance: (wallet.btcBalance + btcQty).roundedBTC(mode: .plain)
            )
            return (nextWallet, btcQty, usdCost)

        case (.sell, .btc(let requestedBTC)):
            guard requestedBTC > 0 else { throw TradingEngineError.invalidOrderAmount }
            let btcQty = requestedBTC.roundedBTC(mode: .down)
            guard btcQty > 0 else { throw TradingEngineError.orderAmountTooSmall }
            guard btcQty <= wallet.btcBalance else { throw TradingEngineError.insufficientBTCBalance }

            let usdProceeds = (btcQty * livePriceUSD).roundedUSD(mode: .down)
            guard usdProceeds > 0 else { throw TradingEngineError.orderAmountTooSmall }

            let nextWallet = WalletBalance(
                usdBalance: (wallet.usdBalance + usdProceeds).roundedUSD(mode: .plain),
                btcBalance: (wallet.btcBalance - btcQty).roundedBTC(mode: .plain)
            )
            return (nextWallet, btcQty, usdProceeds)

        case (.sell, .usd(let targetUSD)):
            guard targetUSD > 0 else { throw TradingEngineError.invalidOrderAmount }
            let btcQty = (targetUSD / livePriceUSD).roundedBTC(mode: .plain)
            guard btcQty > 0 else { throw TradingEngineError.orderAmountTooSmall }
            guard btcQty <= wallet.btcBalance else { throw TradingEngineError.insufficientBTCBalance }

            let usdProceeds = (btcQty * livePriceUSD).roundedUSD(mode: .plain)
            guard usdProceeds > 0 else { throw TradingEngineError.orderAmountTooSmall }

            let nextWallet = WalletBalance(
                usdBalance: (wallet.usdBalance + usdProceeds).roundedUSD(mode: .plain),
                btcBalance: (wallet.btcBalance - btcQty).roundedBTC(mode: .plain)
            )
            return (nextWallet, btcQty, usdProceeds)
        }
    }
}

