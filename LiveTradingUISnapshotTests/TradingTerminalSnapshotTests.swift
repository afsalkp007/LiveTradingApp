import SwiftUI
import TradingLive
import TradingUI
import XCTest

@MainActor
final class TradingTerminalSnapshotTests: XCTestCase {

    func test_terminal_lightMode_portrait() async {
        let vm = await makeStartedViewModel(connectionState: .connected)
        let view = TradingTerminalView(viewModel: vm)
        let image = snapshot(for: view, size: CGSize(width: 393, height: 852), interfaceStyle: .light)
        assert(snapshot: image, named: "terminal_light_portrait")
    }

    func test_terminal_darkMode_portrait() async {
        let vm = await makeStartedViewModel(connectionState: .connected)
        let view = TradingTerminalView(viewModel: vm)
        let image = snapshot(for: view, size: CGSize(width: 393, height: 852), interfaceStyle: .dark)
        assert(snapshot: image, named: "terminal_dark_portrait")
    }

    func test_terminal_reconnectingBanner_darkMode() async {
        let vm = await makeStartedViewModel(connectionState: .reconnecting(attempt: 2))
        let view = TradingTerminalView(viewModel: vm)
        let image = snapshot(for: view, size: CGSize(width: 393, height: 852), interfaceStyle: .dark)
        assert(snapshot: image, named: "terminal_reconnecting_dark")
    }

    func test_terminal_dynamicTypeAX3_lightMode() async {
        let vm = await makeStartedViewModel(connectionState: .connected)
        let view = TradingTerminalView(viewModel: vm)
        let image = snapshot(
            for: view,
            size: CGSize(width: 393, height: 852),
            interfaceStyle: .light,
            contentSizeCategory: .accessibilityExtraExtraExtraLarge
        )
        assert(snapshot: image, named: "terminal_ax3_light")
    }

    func test_terminal_landscape_darkMode() async {
        let vm = await makeStartedViewModel(connectionState: .connected)
        let view = TradingTerminalView(viewModel: vm)
        let image = snapshot(for: view, size: CGSize(width: 852, height: 393), interfaceStyle: .dark)
        assert(snapshot: image, named: "terminal_landscape_dark")
    }

    func test_terminal_iPhoneDuo_unfolded_darkMode() async {
        let vm = await makeStartedViewModel(connectionState: .connected)
        let view = TradingTerminalView(viewModel: vm)
        let image = snapshot(for: view, size: CGSize(width: 820, height: 920), interfaceStyle: .dark)
        assert(snapshot: image, named: "terminal_iphone_duo_dark")
    }

    func test_terminal_historyErrorAndEmptyLedger_darkMode() async {
        let store = SnapshotTradingStore(state: nil)
        let engine = PaperTradingEngine(store: store)
        let loader = DeterministicKlineLoader(result: .failure(KlineLoadFailure.connectivity))
        let stream = DeterministicMarketStream(connectionState: .failed("Socket error"), tickCandle: nil)
        let vm = TradingTerminalViewModel(
            klineLoader: loader,
            marketStream: stream,
            tradingEngine: engine,
            initialConnectionState: .failed("Socket error")
        )
        await vm.start()
        await waitUntil {
            vm.connectionState == .failed("Socket error")
                && vm.historyErrorMessage != nil
                && !vm.isLoadingHistory
        }

        let view = TradingTerminalView(viewModel: vm)
        let image = snapshot(for: view, size: CGSize(width: 393, height: 1260), interfaceStyle: .dark)
        assert(snapshot: image, named: "terminal_history_error_empty_dark")
    }

    func test_terminal_sellValidationWarning_lightMode() async {
        let vm = await makeStartedViewModel(connectionState: .connected)
        vm.orderSide = .sell
        vm.inputMode = .btc
        vm.amountText = "1.5"

        let view = TradingTerminalView(viewModel: vm)
        let image = snapshot(for: view, size: CGSize(width: 393, height: 1260), interfaceStyle: .light)
        assert(snapshot: image, named: "terminal_sell_validation_light")
    }

    // MARK: - Deterministic Fixtures

    private func makeStartedViewModel(connectionState: StreamConnectionState) async -> TradingTerminalViewModel {
        let candles = makeSampleCandles()
        let wallet = WalletBalance(
            usdBalance: Decimal(string: "5240.00")!,
            btcBalance: Decimal(string: "0.0525")!
        )
        let trades = [
            ExecutedTrade(
                id: UUID(uuidString: "11111111-1111-1111-1111-111111111111")!,
                side: .buy,
                btcQuantity: Decimal(string: "0.0225")!,
                executionPriceUSD: Decimal(string: "96200.00")!,
                usdTotal: Decimal(string: "2164.50")!,
                executedAt: Date(timeIntervalSince1970: 1_700_002_000)
            ),
            ExecutedTrade(
                id: UUID(uuidString: "22222222-2222-2222-2222-222222222222")!,
                side: .buy,
                btcQuantity: Decimal(string: "0.0300")!,
                executionPriceUSD: Decimal(string: "94500.00")!,
                usdTotal: Decimal(string: "2835.00")!,
                executedAt: Date(timeIntervalSince1970: 1_700_001_000)
            )
        ]

        let store = SnapshotTradingStore(state: TradingAccountState(wallet: wallet, trades: trades))
        let engine = PaperTradingEngine(store: store)
        let loader = DeterministicKlineLoader(result: .success(candles))
        let stream = DeterministicMarketStream(connectionState: connectionState, tickCandle: candles.last)

        let vm = TradingTerminalViewModel(
            klineLoader: loader,
            marketStream: stream,
            tradingEngine: engine,
            initialWallet: wallet,
            initialTrades: trades,
            initialCandles: candles,
            initialLivePriceUSD: candles.last?.close,
            initialConnectionState: connectionState
        )
        await vm.start()
        await waitUntil {
            vm.connectionState == connectionState
                && vm.livePriceUSD == candles.last?.close
                && !vm.isLoadingHistory
        }
        vm.amountText = "1000"
        return vm
    }

    private func waitUntil(_ condition: () -> Bool) async {
        for _ in 0..<200 {
            if condition() { return }
            try? await Task.sleep(for: .milliseconds(10))
        }
    }

    private func makeSampleCandles() -> [Candle] {
        let baseDate = Date(timeIntervalSince1970: 1_700_000_000)
        let closes: [Double] = [
            94100, 94350, 94200, 94550, 94800, 94620, 94950, 95200,
            95050, 95400, 95180, 95600, 95900, 95720, 96100, 95880,
            96250, 96400, 96150, 96580, 96820, 96650, 96940, 97120
        ]
        return closes.enumerated().map { index, close in
            let open = index == 0 ? 93950 : closes[index - 1]
            let high = max(open, close) + 180
            let low = min(open, close) - 160
            let openTime = baseDate.addingTimeInterval(Double(index) * 60)
            return Candle(
                openTime: openTime,
                closeTime: openTime.addingTimeInterval(59),
                open: Decimal(open),
                high: Decimal(high),
                low: Decimal(low),
                close: Decimal(close),
                volume: Decimal(12 + index),
                isClosed: index < closes.count - 1
            )
        }
    }
}

private final class DeterministicKlineLoader: KlineLoader, @unchecked Sendable {
    private let result: Result<[Candle], Error>

    init(result: Result<[Candle], Error>) {
        self.result = result
    }

    func loadKlines(symbol: String, interval: Timeframe, limit: Int) async throws -> [Candle] {
        try result.get()
    }
}

private final class DeterministicMarketStream: LiveMarketStream, @unchecked Sendable {
    private let connectionState: StreamConnectionState
    private let tickCandle: Candle?

    init(connectionState: StreamConnectionState, tickCandle: Candle?) {
        self.connectionState = connectionState
        self.tickCandle = tickCandle
    }

    func streamKlines(symbol: String, interval: Timeframe) -> AsyncStream<MarketStreamEvent> {
        AsyncStream { continuation in
            continuation.yield(.stateChanged(connectionState))
            if let tickCandle {
                continuation.yield(.tick(MarketTick(price: tickCandle.close, candle: tickCandle, receivedAt: tickCandle.closeTime)))
            }
            continuation.finish()
        }
    }
}

private actor SnapshotTradingStore: TradingStore {
    private var state: TradingAccountState?

    init(state: TradingAccountState?) {
        self.state = state
    }

    func loadAccountState() async throws -> TradingAccountState? { state }
    func saveTradeExecution(wallet: WalletBalance, trade: ExecutedTrade) async throws {}
    func resetAccount(initialWallet: WalletBalance) async throws {}
}
