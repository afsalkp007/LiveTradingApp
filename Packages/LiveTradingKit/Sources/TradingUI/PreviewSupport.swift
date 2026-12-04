#if DEBUG
import Foundation
import TradingLive

@MainActor
enum PreviewFixtures {
    static let livePriceUSD: Decimal = 97_120

    static let wallet = WalletBalance(
        usdBalance: Decimal(string: "5240.00")!,
        btcBalance: Decimal(string: "0.0525")!
    )

    static let trades: [ExecutedTrade] = [
        ExecutedTrade(
            id: UUID(),
            side: .sell,
            btcQuantity: Decimal(string: "0.0100")!,
            executionPriceUSD: Decimal(string: "97000.00")!,
            usdTotal: Decimal(string: "970.00")!,
            executedAt: Date().addingTimeInterval(-300)
        ),
        ExecutedTrade(
            id: UUID(),
            side: .buy,
            btcQuantity: Decimal(string: "0.0625")!,
            executionPriceUSD: Decimal(string: "94500.00")!,
            usdTotal: Decimal(string: "5906.25")!,
            executedAt: Date().addingTimeInterval(-1_800)
        )
    ]

    static let candles: [Candle] = {
        let baseDate = Date(timeIntervalSince1970: 1_700_000_000)
        let closes: [Double] = [
            94100, 94350, 94200, 94550, 94800, 94620, 94950, 95200,
            95050, 95400, 95180, 95600, 95900, 95720, 96100, 95880,
            96250, 96400, 96150, 96580, 96820, 96650, 96940, 97120
        ]
        return closes.enumerated().map { index, close in
            let open = index == 0 ? 93950 : closes[index - 1]
            let openTime = baseDate.addingTimeInterval(Double(index) * 60)
            return Candle(
                openTime: openTime,
                closeTime: openTime.addingTimeInterval(59),
                open: Decimal(open),
                high: Decimal(max(open, close) + 180),
                low: Decimal(min(open, close) - 160),
                close: Decimal(close),
                volume: Decimal(12 + index),
                isClosed: index < closes.count - 1
            )
        }
    }()

    static var portfolioSummary: PortfolioSummary {
        PaperTradingEngine.portfolioSummary(for: wallet, livePriceUSD: livePriceUSD)
    }

    static var lossPortfolioSummary: PortfolioSummary {
        PaperTradingEngine.portfolioSummary(for: wallet, livePriceUSD: 84_000)
    }

    static func makeViewModel(
        connectionState: StreamConnectionState = .connected,
        orderSide: TradeSide = .buy,
        inputMode: OrderInputMode = .usd,
        amountText: String = "1000",
        historyFailure: Error? = nil
    ) -> TradingTerminalViewModel {
        let store = InMemoryTradingStore(
            initialState: TradingAccountState(wallet: wallet, trades: trades)
        )
        let engine = PaperTradingEngine(store: store)
        let loader = PreviewKlineLoader(candles: candles, failure: historyFailure)
        let stream = PreviewMarketStream(
            connectionState: connectionState,
            tickCandle: historyFailure == nil ? candles.last : nil
        )
        let vm = TradingTerminalViewModel(
            klineLoader: loader,
            marketStream: stream,
            tradingEngine: engine,
            initialWallet: wallet,
            initialTrades: trades,
            initialCandles: historyFailure == nil ? candles : [],
            initialLivePriceUSD: historyFailure == nil ? candles.last?.close : nil,
            initialConnectionState: connectionState
        )
        vm.orderSide = orderSide
        vm.inputMode = inputMode
        vm.amountText = amountText
        return vm
    }
}

private final class PreviewKlineLoader: KlineLoader, @unchecked Sendable {
    private let candles: [Candle]
    private let failure: Error?

    init(candles: [Candle], failure: Error?) {
        self.candles = candles
        self.failure = failure
    }

    func loadKlines(symbol: String, interval: Timeframe, limit: Int) async throws -> [Candle] {
        if let failure { throw failure }
        return candles
    }
}

private final class PreviewMarketStream: LiveMarketStream, @unchecked Sendable {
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
                continuation.yield(
                    .tick(
                        MarketTick(
                            price: tickCandle.close,
                            candle: tickCandle,
                            receivedAt: tickCandle.closeTime
                        )
                    )
                )
            }
            continuation.finish()
        }
    }
}
#endif

