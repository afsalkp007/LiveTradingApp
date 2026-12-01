import Foundation
import TradingDomain
import TradingNetworking
import TradingPersistence
import TradingPresentation
import TradingUI

/// Composition root assembling networking, persistence, trading engine, and UI modules.
@MainActor
enum AppComposer {
    static let persistenceFailureMessage = "Saved paper account could not be opened. Buy and sell are disabled so existing balances are not overwritten."

    static func makeRootView(storeURL: URL? = nil, inMemory: Bool = false) -> TradingTerminalView {
        let viewModel = makeTerminalViewModel(storeURL: storeURL, inMemory: inMemory)
        return TradingTerminalView(viewModel: viewModel)
    }

    static func makeTerminalViewModel(
        storeURL: URL? = nil,
        inMemory: Bool = false,
        klineLoader: KlineLoader? = nil,
        marketStream: LiveMarketStream? = nil,
        makeStore: (() throws -> TradingStore)? = nil
    ) -> TradingTerminalViewModel {
        let httpClient = URLSessionHTTPClient()
        let loader = klineLoader ?? RemoteKlineLoader(client: httpClient)
        let stream = marketStream ?? BinanceLiveMarketStream()
        let resolved = resolveStore(storeURL: storeURL, inMemory: inMemory, makeStore: makeStore)

        let engine = PaperTradingEngine(store: resolved.store)
        return TradingTerminalViewModel(
            klineLoader: loader,
            marketStream: stream,
            tradingEngine: engine,
            persistenceErrorMessage: resolved.persistenceErrorMessage
        )
    }

    private static func resolveStore(
        storeURL: URL?,
        inMemory: Bool,
        makeStore: (() throws -> TradingStore)?
    ) -> (store: TradingStore, persistenceErrorMessage: String?) {
        if inMemory {
            return (InMemoryTradingStore(), nil)
        }

        do {
            let store = try makeStore?() ?? SwiftDataTradingStore(storeURL: storeURL)
            return (store, nil)
        } catch {
            return (UnavailableTradingStore(), persistenceFailureMessage)
        }
    }
}

/// Refuses every account mutation when the on-disk store cannot be opened.
private struct UnavailableTradingStore: TradingStore {
    struct Failure: Error {}

    func loadAccountState() async throws -> TradingAccountState? {
        throw Failure()
    }

    func saveTradeExecution(wallet: WalletBalance, trade: ExecutedTrade) async throws {
        throw Failure()
    }

    func resetAccount(initialWallet: WalletBalance) async throws {
        throw Failure()
    }
}

