import XCTest
import TradingDomain
@testable import TradingPresentation

@MainActor
final class TradingTerminalViewModelTests: XCTestCase {

    func test_start_loadsWalletAndHistoricalCandles() async {
        let candles = [makeCandle(offsetSeconds: 0, close: 94_000), makeCandle(offsetSeconds: 60, close: 95_000)]
        let loader = KlineLoaderStub(result: .success(candles))
        let stream = LiveMarketStreamStub()
        let sut = makeSUT(loader: loader, stream: stream)

        await sut.start()

        XCTAssertEqual(sut.candles, candles)
        XCTAssertEqual(sut.wallet, WalletBalance(usdBalance: 10_000, btcBalance: 0))
        XCTAssertEqual(sut.livePriceUSD, 95_000)
        XCTAssertNil(sut.historyErrorMessage)
    }

    func test_start_whenHistoryFails_setsHistoryErrorMessage() async {
        let loader = KlineLoaderStub(result: .failure(NSError(domain: "net", code: -1009)))
        let stream = LiveMarketStreamStub()
        let sut = makeSUT(loader: loader, stream: stream)

        await sut.start()

        XCTAssertTrue(sut.candles.isEmpty)
        XCTAssertNotNil(sut.historyErrorMessage)
    }

    func test_liveStreamTick_updatesCurrentCandleOrAppendsNewCandleAndUpdatesDirection() async {
        let c1 = makeCandle(offsetSeconds: 0, close: 95_000)
        let loader = KlineLoaderStub(result: .success([c1]))
        let stream = LiveMarketStreamStub()
        let sut = makeSUT(loader: loader, stream: stream)

        await sut.start()
        stream.send(.stateChanged(.connected))

        // Update existing open candle
        let updatedC1 = makeCandle(offsetSeconds: 0, close: 95_500, isClosed: false)
        stream.send(.tick(MarketTick(price: 95_500, candle: updatedC1, receivedAt: Date())))
        await waitUntil { sut.livePriceUSD == 95_500 }

        XCTAssertEqual(sut.candles.count, 1)
        XCTAssertEqual(sut.candles.last?.close, 95_500)
        XCTAssertEqual(sut.livePriceUSD, 95_500)
        XCTAssertEqual(sut.priceDirection, .up)

        // Append next candle
        let c2 = makeCandle(offsetSeconds: 60, close: 95_200, isClosed: false)
        stream.send(.tick(MarketTick(price: 95_200, candle: c2, receivedAt: Date())))
        await waitUntil { sut.livePriceUSD == 95_200 }

        XCTAssertEqual(sut.candles.count, 2)
        XCTAssertEqual(sut.livePriceUSD, 95_200)
        XCTAssertEqual(sut.priceDirection, .down)
    }

    func test_canSubmitOrder_isDisabledWhenWebSocketIsNotLive() async {
        let c1 = makeCandle(offsetSeconds: 0, close: 100_000)
        let loader = KlineLoaderStub(result: .success([c1]))
        let stream = LiveMarketStreamStub()
        let sut = makeSUT(loader: loader, stream: stream)

        await sut.start()
        sut.amountText = "500"

        // Not connected yet
        XCTAssertFalse(sut.canSubmitOrder)
        XCTAssertNotNil(sut.stalePriceBannerMessage)

        // Connected + live tick
        stream.send(.stateChanged(.connected))
        stream.send(.tick(MarketTick(price: 100_000, candle: c1, receivedAt: Date())))
        await waitUntil { sut.canSubmitOrder }

        XCTAssertTrue(sut.canSubmitOrder)
        XCTAssertNil(sut.stalePriceBannerMessage)

        // Reconnecting disables trading
        stream.send(.stateChanged(.reconnecting(attempt: 1)))
        await waitUntil { !sut.canSubmitOrder }

        XCTAssertFalse(sut.canSubmitOrder)
        XCTAssertNotNil(sut.stalePriceBannerMessage)
    }

    func test_submitOrder_executesBuyAndSellAtLivePriceAndUpdatesPortfolio() async {
        let c1 = makeCandle(offsetSeconds: 0, close: 100_000)
        let loader = KlineLoaderStub(result: .success([c1]))
        let stream = LiveMarketStreamStub()
        let sut = makeSUT(loader: loader, stream: stream)

        await sut.start()
        stream.send(.stateChanged(.connected))
        stream.send(.tick(MarketTick(price: 100_000, candle: c1, receivedAt: Date())))
        await waitUntil { sut.connectionState.isLive }

        // Buy 25% ($2,500 -> 0.025 BTC)
        sut.orderSide = .buy
        sut.selectPercentage(Decimal(string: "0.25")!)
        await sut.submitOrder()

        XCTAssertEqual(sut.wallet.usdBalance, 7_500)
        XCTAssertEqual(sut.wallet.btcBalance, Decimal(string: "0.025")!)
        XCTAssertEqual(sut.trades.count, 1)
        XCTAssertEqual(sut.trades.first?.side, .buy)
        XCTAssertEqual(sut.amountText, "")

        // Price rises to $120,000 -> portfolio = $7,500 + 0.025 * 120,000 = $10,500 (+$500)
        stream.send(.tick(MarketTick(price: 120_000, candle: makeCandle(offsetSeconds: 60, close: 120_000), receivedAt: Date())))
        await waitUntil { sut.livePriceUSD == 120_000 }

        XCTAssertEqual(sut.portfolio.totalValueUSD, 10_500)
        XCTAssertEqual(sut.portfolio.netPnLUSD, 500)

        // Sell 100% of BTC at $120,000
        sut.orderSide = .sell
        sut.selectPercentage(1)
        await sut.submitOrder()

        XCTAssertEqual(sut.wallet.btcBalance, 0)
        XCTAssertEqual(sut.wallet.usdBalance, 10_500)
        XCTAssertEqual(sut.trades.count, 2)
        XCTAssertEqual(sut.trades.first?.side, .sell)
    }

    func test_switchTimeframe_reloadsHistoryAndRestartsStream() async {
        let loader = KlineLoaderStub(result: .success([makeCandle(offsetSeconds: 0, close: 95_000)]))
        let stream = LiveMarketStreamStub()
        let sut = makeSUT(loader: loader, stream: stream)

        await sut.start()
        await sut.selectTimeframe(.oneHour)

        XCTAssertEqual(sut.selectedTimeframe, .oneHour)
        XCTAssertEqual(loader.requestedTimeframes, [.oneMinute, .oneHour])
        XCTAssertEqual(stream.streamedTimeframes, [.oneMinute, .oneHour])
    }

    func test_rapidTimeframeSwitch_discardsSupersededHistoryResponse() async {
        let loader = ControlledKlineLoader()
        let stream = LiveMarketStreamStub()
        let engine = PaperTradingEngine(store: InMemoryTradingStoreStub())
        let sut = TradingTerminalViewModel(klineLoader: loader, marketStream: stream, tradingEngine: engine)
        let fiveMinuteCandles = [makeCandle(offsetSeconds: 0, close: 95_000)]
        let oneHourCandles = [makeCandle(offsetSeconds: 3_600, close: 100_000)]

        let firstSelection = Task { await sut.selectTimeframe(.fiveMinutes) }
        await waitForPendingLoads(loader, count: 1)

        let secondSelection = Task { await sut.selectTimeframe(.oneHour) }
        await waitForPendingLoads(loader, count: 2)

        await loader.resume(timeframe: .oneHour, with: oneHourCandles)
        await secondSelection.value
        await loader.resume(timeframe: .fiveMinutes, with: fiveMinuteCandles)
        await firstSelection.value

        XCTAssertEqual(sut.selectedTimeframe, .oneHour)
        XCTAssertEqual(sut.candles, oneHourCandles)
        XCTAssertFalse(sut.isLoadingHistory)
    }

    func test_resetAccount_restoresInitialWalletAndClearsTrades() async {
        let c1 = makeCandle(offsetSeconds: 0, close: 100_000)
        let loader = KlineLoaderStub(result: .success([c1]))
        let stream = LiveMarketStreamStub()
        let sut = makeSUT(loader: loader, stream: stream)

        await sut.start()
        stream.send(.stateChanged(.connected))
        stream.send(.tick(MarketTick(price: 100_000, candle: c1, receivedAt: Date())))
        await waitUntil { sut.connectionState.isLive }

        sut.amountText = "1000"
        await sut.submitOrder()
        XCTAssertEqual(sut.trades.count, 1)

        await sut.resetAccount()

        XCTAssertEqual(sut.wallet, .initial)
        XCTAssertTrue(sut.trades.isEmpty)
    }

    func test_historyFailures_mapToDistinctUserFacingMessages() async {
        let cases: [(KlineLoadFailure, String)] = [
            (.connectivity, "No connection. Historical BTC/USD candles could not be loaded."),
            (.invalidData, "Historical BTC/USD candles were unreadable."),
            (.unacceptableStatus(429), "Binance rate limit reached. Try again shortly."),
            (.unacceptableStatus(451), "Market data is unavailable in this region."),
            (.unacceptableStatus(503), "Binance market data is temporarily unavailable.")
        ]

        for (failure, expectedMessage) in cases {
            let loader = KlineLoaderStub(result: .failure(failure))
            let sut = makeSUT(loader: loader, stream: LiveMarketStreamStub())
            await sut.start()
            XCTAssertEqual(sut.historyErrorMessage, expectedMessage)
        }
    }

    func test_selectTimeframe_setsConnectionStateToConnectingBeforeNewStreamTicks() async {
        let c1 = makeCandle(offsetSeconds: 0, close: 95_000)
        let loader = KlineLoaderStub(result: .success([c1]))
        let stream = LiveMarketStreamStub()
        let sut = makeSUT(loader: loader, stream: stream)

        await sut.start()
        stream.send(.stateChanged(.connected))
        await waitUntil { sut.connectionState.isLive }
        sut.amountText = "500"
        XCTAssertTrue(sut.canSubmitOrder)

        await sut.selectTimeframe(.fifteenMinutes)

        XCTAssertEqual(sut.connectionState, .connecting)
        XCTAssertFalse(sut.canSubmitOrder)
    }

    func test_handleDidBecomeActive_resubscribesOnlyAfterStart() async {
        let loader = KlineLoaderStub(result: .success([makeCandle(offsetSeconds: 0, close: 95_000)]))
        let stream = LiveMarketStreamStub()
        let sut = makeSUT(loader: loader, stream: stream)

        sut.handleDidBecomeActive()
        XCTAssertTrue(stream.streamedTimeframes.isEmpty)

        await sut.start()
        XCTAssertEqual(stream.streamedTimeframes, [.oneMinute])

        sut.handleDidBecomeActive()
        XCTAssertEqual(stream.streamedTimeframes, [.oneMinute, .oneMinute])
        XCTAssertEqual(sut.connectionState, .connecting)
    }

    func test_stopStream_marksConnectionDisconnectedAndCanResumeWhenActive() async {
        let c1 = makeCandle(offsetSeconds: 0, close: 100_000)
        let loader = KlineLoaderStub(result: .success([c1]))
        let stream = LiveMarketStreamStub()
        let sut = makeSUT(loader: loader, stream: stream)

        await sut.start()
        stream.send(.stateChanged(.connected))
        stream.send(.tick(MarketTick(price: 100_000, candle: c1, receivedAt: Date())))
        await waitUntil { sut.connectionState.isLive }
        sut.amountText = "500"
        XCTAssertTrue(sut.canSubmitOrder)

        sut.stopStream()
        XCTAssertEqual(sut.connectionState, .disconnected)
        XCTAssertFalse(sut.canSubmitOrder)

        sut.handleDidBecomeActive()
        XCTAssertEqual(stream.streamedTimeframes, [.oneMinute, .oneMinute])
        XCTAssertEqual(sut.connectionState, .connecting)
    }

    func test_persistenceErrorMessage_disablesOrdersAndReset() async {
        let c1 = makeCandle(offsetSeconds: 0, close: 100_000)
        let loader = KlineLoaderStub(result: .success([c1]))
        let stream = LiveMarketStreamStub()
        let engine = PaperTradingEngine(store: InMemoryTradingStoreStub())
        let errorMessage = "Saved paper account could not be opened."
        let sut = TradingTerminalViewModel(
            klineLoader: loader,
            marketStream: stream,
            tradingEngine: engine,
            persistenceErrorMessage: errorMessage
        )

        await sut.start()
        stream.send(.stateChanged(.connected))
        stream.send(.tick(MarketTick(price: 100_000, candle: c1, receivedAt: Date())))
        await waitUntil { sut.connectionState.isLive }

        sut.amountText = "500"
        XCTAssertFalse(sut.canSubmitOrder)

        await sut.submitOrder()
        XCTAssertEqual(sut.orderFeedback, .error(errorMessage))
        XCTAssertTrue(sut.trades.isEmpty)

        await sut.resetAccount()
        XCTAssertEqual(sut.orderFeedback, .error(errorMessage))
    }

    // MARK: - Helpers

    private func waitUntil(_ condition: () -> Bool) async {
        for _ in 0..<50 {
            if condition() { return }
            try? await Task.sleep(for: .milliseconds(10))
        }
    }

    private func waitForPendingLoads(_ loader: ControlledKlineLoader, count: Int) async {
        for _ in 0..<50 {
            if await loader.pendingLoadCount == count { return }
            try? await Task.sleep(for: .milliseconds(10))
        }
        XCTFail("Expected \(count) pending load(s).")
    }

    private func makeSUT(loader: KlineLoaderStub, stream: LiveMarketStreamStub) -> TradingTerminalViewModel {
        let engine = PaperTradingEngine(store: InMemoryTradingStoreStub())
        return TradingTerminalViewModel(klineLoader: loader, marketStream: stream, tradingEngine: engine)
    }

    private func makeCandle(offsetSeconds: TimeInterval, close: Decimal, isClosed: Bool = true) -> Candle {
        let openTime = Date(timeIntervalSince1970: 1_700_000_000 + offsetSeconds)
        return Candle(
            openTime: openTime,
            closeTime: openTime.addingTimeInterval(59),
            open: close - 100,
            high: close + 100,
            low: close - 200,
            close: close,
            volume: 10,
            isClosed: isClosed
        )
    }
}

private final class KlineLoaderStub: KlineLoader, @unchecked Sendable {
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

private actor ControlledKlineLoader: KlineLoader {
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

private final class LiveMarketStreamStub: LiveMarketStream, @unchecked Sendable {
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

private actor InMemoryTradingStoreStub: TradingStore {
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

