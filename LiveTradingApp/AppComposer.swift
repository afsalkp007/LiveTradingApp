import Foundation
import TradingDomain
import TradingNetworking
import TradingPersistence
import TradingPresentation
import TradingUI

/// Composition root assembling networking, persistence, trading engine, and UI modules.
@MainActor
enum AppComposer {
    static func makeRootView(storeURL: URL? = nil, inMemory: Bool = false) -> TradingTerminalView {
        let viewModel = makeTerminalViewModel(storeURL: storeURL, inMemory: inMemory)
        return TradingTerminalView(viewModel: viewModel)
    }

    static func makeTerminalViewModel(
        storeURL: URL? = nil,
        inMemory: Bool = false,
        klineLoader: KlineLoader? = nil,
        marketStream: LiveMarketStream? = nil
    ) -> TradingTerminalViewModel {
        let httpClient = URLSessionHTTPClient()
        let loader = klineLoader ?? RemoteKlineLoader(client: httpClient)
        let stream = marketStream ?? BinanceLiveMarketStream()
        let store: TradingStore

        if inMemory {
            store = InMemoryTradingStore()
        } else if let swiftDataStore = try? SwiftDataTradingStore(storeURL: storeURL) {
            store = swiftDataStore
        } else {
            store = InMemoryTradingStore()
        }

        let engine = PaperTradingEngine(store: store)
        return TradingTerminalViewModel(
            klineLoader: loader,
            marketStream: stream,
            tradingEngine: engine
        )
    }
}

