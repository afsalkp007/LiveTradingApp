import Foundation
import TradingDomain

/// Lightweight thread-safe in-memory `TradingStore` for unit tests and SwiftUI Previews.
public actor InMemoryTradingStore: TradingStore {
    private var state: TradingAccountState?

    public init(initialState: TradingAccountState? = nil) {
        self.state = initialState
    }

    public func loadAccountState() async throws -> TradingAccountState? {
        state
    }

    public func saveTradeExecution(wallet: WalletBalance, trade: ExecutedTrade) async throws {
        let currentTrades = state?.trades ?? []
        let updatedTrades = ([trade] + currentTrades).sorted { $0.executedAt > $1.executedAt }
        state = TradingAccountState(wallet: wallet, trades: updatedTrades)
    }

    public func resetAccount(initialWallet: WalletBalance) async throws {
        state = TradingAccountState(wallet: initialWallet, trades: [])
    }
}

