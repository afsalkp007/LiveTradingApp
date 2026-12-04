import Foundation
import TradingLive
import TradingUI

/// Composition root assembling networking, persistence, trading engine, and UI modules.
@MainActor
enum AppComposer {
    static var persistenceFailureMessage: String {
        TradingStrings.persistenceUnavailableError
    }

    static func makeRootView(storeURL: URL? = nil, inMemory: Bool = false) -> TradingTerminalView {
        makeRootScene(storeURL: storeURL, inMemory: inMemory).view
    }

    static func makeRootScene(
        storeURL: URL? = nil,
        inMemory: Bool = false,
        httpClient: HTTPClient? = nil,
        socketFactory: WebSocketTaskFactory? = nil,
        loaderRetryDelay: (@Sendable (Int) -> Duration)? = nil,
        streamReconnectDelay: (@Sendable (Int) -> Duration)? = nil,
        makeStore: (() throws -> TradingStore)? = nil
    ) -> (view: TradingTerminalView, viewModel: TradingTerminalViewModel) {
        let viewModel = makeTerminalViewModel(
            storeURL: storeURL,
            inMemory: inMemory,
            httpClient: httpClient,
            socketFactory: socketFactory,
            loaderRetryDelay: loaderRetryDelay,
            streamReconnectDelay: streamReconnectDelay,
            makeStore: makeStore
        )
        return (TradingTerminalView(viewModel: viewModel), viewModel)
    }

    static func makeTerminalViewModel(
        storeURL: URL? = nil,
        inMemory: Bool = false,
        httpClient: HTTPClient? = nil,
        socketFactory: WebSocketTaskFactory? = nil,
        klineLoader: KlineLoader? = nil,
        marketStream: LiveMarketStream? = nil,
        loaderRetryDelay: (@Sendable (Int) -> Duration)? = nil,
        streamReconnectDelay: (@Sendable (Int) -> Duration)? = nil,
        makeStore: (() throws -> TradingStore)? = nil
    ) -> TradingTerminalViewModel {
        let loader = klineLoader ?? makeKlineLoader(httpClient: httpClient, retryDelay: loaderRetryDelay)
        let stream = marketStream ?? makeMarketStream(socketFactory: socketFactory, reconnectDelay: streamReconnectDelay)
        let resolved = resolveStore(storeURL: storeURL, inMemory: inMemory, makeStore: makeStore)

        let engine = PaperTradingEngine(store: resolved.store)
        return TradingTerminalViewModel(
            klineLoader: loader,
            marketStream: stream,
            tradingEngine: engine,
            persistenceErrorMessage: resolved.persistenceErrorMessage
        )
    }

    private static func makeKlineLoader(
        httpClient: HTTPClient?,
        retryDelay: (@Sendable (Int) -> Duration)?
    ) -> KlineLoader {
        let client = httpClient ?? URLSessionHTTPClient()
        let primary = RemoteKlineLoader(client: client)
        guard let retryDelay else {
            return RetryingKlineLoader(decoratee: primary)
        }
        return RetryingKlineLoader(decoratee: primary, retryDelay: retryDelay)
    }

    private static func makeMarketStream(
        socketFactory: WebSocketTaskFactory?,
        reconnectDelay: (@Sendable (Int) -> Duration)?
    ) -> LiveMarketStream {
        let factory = socketFactory ?? URLSessionWebSocketFactory(
            session: URLSession(configuration: .default)
        )
        guard let reconnectDelay else {
            return BinanceLiveMarketStream(socketFactory: factory)
        }
        return BinanceLiveMarketStream(socketFactory: factory, reconnectDelay: reconnectDelay)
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

