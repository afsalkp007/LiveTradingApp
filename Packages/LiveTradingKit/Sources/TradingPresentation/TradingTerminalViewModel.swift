import Foundation
import Observation
import TradingDomain

public enum PriceDirection: Equatable, Sendable {
    case up
    case down
    case neutral
}

public enum OrderInputMode: String, CaseIterable, Sendable {
    case usd = "USD"
    case btc = "BTC"
}

public enum OrderFeedback: Equatable, Sendable {
    case success(String)
    case error(String)
}

/// Main presentation model coordinating live market candles, offline order execution, and wallet ledger.
@MainActor
@Observable
public final class TradingTerminalViewModel {
    private let symbol = "BTCUSDT"
    private let historyLimit = 120
    private let klineLoader: KlineLoader
    private let marketStream: LiveMarketStream
    private let tradingEngine: PaperTradingEngine

    private let streamTaskBox = StreamTaskBox()
    private var hasStarted = false

    // MARK: - Market & Chart State

    public private(set) var candles: [Candle]
    public private(set) var selectedTimeframe: Timeframe = .oneMinute
    public private(set) var livePriceUSD: Decimal?
    public private(set) var previousPriceUSD: Decimal?
    public private(set) var priceDirection: PriceDirection = .neutral
    public private(set) var connectionState: StreamConnectionState
    public private(set) var isLoadingHistory = false
    public private(set) var historyErrorMessage: String?

    // MARK: - Wallet & Ledger State

    public private(set) var wallet: WalletBalance
    public private(set) var trades: [ExecutedTrade]

    // MARK: - Order Ticket State

    public var orderSide: TradeSide = .buy {
        didSet {
            if oldValue != orderSide {
                amountText = ""
                orderFeedback = nil
            }
        }
    }

    public var inputMode: OrderInputMode = .usd {
        didSet {
            if oldValue != inputMode {
                amountText = ""
                orderFeedback = nil
            }
        }
    }

    public var amountText: String = "" {
        didSet {
            if oldValue != amountText, orderFeedback != nil {
                orderFeedback = nil
            }
        }
    }

    public private(set) var isSubmittingOrder = false
    public var orderFeedback: OrderFeedback?
    public private(set) var persistenceErrorMessage: String?

    public init(
        klineLoader: KlineLoader,
        marketStream: LiveMarketStream,
        tradingEngine: PaperTradingEngine,
        initialWallet: WalletBalance = .initial,
        initialTrades: [ExecutedTrade] = [],
        initialCandles: [Candle] = [],
        initialLivePriceUSD: Decimal? = nil,
        initialConnectionState: StreamConnectionState = .disconnected,
        persistenceErrorMessage: String? = nil
    ) {
        self.klineLoader = klineLoader
        self.marketStream = marketStream
        self.tradingEngine = tradingEngine
        self.wallet = initialWallet
        self.trades = initialTrades
        self.candles = initialCandles
        self.livePriceUSD = initialLivePriceUSD ?? initialCandles.last?.close
        self.connectionState = initialConnectionState
        self.persistenceErrorMessage = persistenceErrorMessage
    }

    deinit {
        streamTaskBox.cancel()
    }

    // MARK: - Derived State

    public var portfolio: PortfolioSummary {
        PaperTradingEngine.portfolioSummary(for: wallet, livePriceUSD: livePriceUSD)
    }

    public var parsedAmount: Decimal? {
        let trimmed = amountText
            .replacingOccurrences(of: ",", with: ".")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let value = Decimal(string: trimmed), value > 0 else {
            return nil
        }
        return value
    }

    public var effectiveInputMode: OrderInputMode {
        orderSide == .buy ? inputMode : (inputMode == .btc ? .btc : .usd)
    }

    public var stalePriceBannerMessage: String? {
        switch connectionState {
        case .connected:
            return nil
        case .connecting:
            return "Connecting to live BTC/USD market stream…"
        case .reconnecting(let attempt):
            return "Live feed interrupted. Reconnecting (attempt \(attempt))… Orders paused until live price resumes."
        case .disconnected:
            return "Market stream offline. Orders paused until live price resumes."
        case .failed(let reason):
            return "Stream unavailable (\(reason)). Reconnect before placing orders."
        }
    }

    public var estimatedOrderSummary: String? {
        guard let amount = parsedAmount, let price = livePriceUSD, price > 0 else { return nil }
        switch (orderSide, inputMode) {
        case (.buy, .usd):
            let estBTC = (amount / price).roundedBTC(mode: .down)
            return "Est. receive \(TradingFormatters.formatBTC(estBTC))"
        case (.buy, .btc):
            let estUSD = (amount * price).roundedUSD(mode: .up)
            return "Est. cost \(TradingFormatters.formatUSD(estUSD, includeCode: true))"
        case (.sell, .btc):
            let estUSD = (amount * price).roundedUSD(mode: .down)
            return "Est. receive \(TradingFormatters.formatUSD(estUSD, includeCode: true))"
        case (.sell, .usd):
            let estBTC = (amount / price).roundedBTC(mode: .plain)
            return "Est. sell \(TradingFormatters.formatBTC(estBTC))"
        }
    }

    public var validationWarning: String? {
        guard connectionState.isLive, let price = livePriceUSD, price > 0 else {
            return nil
        }
        guard let amount = parsedAmount else {
            return nil
        }
        switch (orderSide, inputMode) {
        case (.buy, .usd):
            if amount > wallet.usdBalance { return "Insufficient USD balance" }
        case (.buy, .btc):
            if (amount * price).roundedUSD(mode: .up) > wallet.usdBalance { return "Insufficient USD balance" }
        case (.sell, .btc):
            if amount.roundedBTC(mode: .down) > wallet.btcBalance { return "Insufficient BTC balance" }
        case (.sell, .usd):
            if (amount / price).roundedBTC(mode: .plain) > wallet.btcBalance { return "Insufficient BTC balance" }
        }
        return nil
    }

    public var canSubmitOrder: Bool {
        guard persistenceErrorMessage == nil,
              connectionState.isLive,
              let price = livePriceUSD, price > 0,
              parsedAmount != nil,
              validationWarning == nil,
              !isSubmittingOrder
        else {
            return false
        }
        return true
    }

    public var sessionChangePercent: Decimal? {
        guard let firstOpen = candles.first?.open, firstOpen > 0, let current = livePriceUSD else {
            return nil
        }
        return (((current - firstOpen) / firstOpen) * 100).rounded(scale: 2, mode: .plain)
    }

    // MARK: - Lifecycle & Market Data

    public func startIfNeeded() async {
        guard !hasStarted else { return }
        await start()
    }

    public func start() async {
        hasStarted = true
        if persistenceErrorMessage == nil {
            await loadPersistedAccount()
        }
        await reloadMarketData(for: selectedTimeframe)
    }

    /// Drops a socket that iOS may have suspended and subscribes again.
    public func handleDidBecomeActive() {
        guard hasStarted else { return }
        startMarketStream(for: selectedTimeframe)
    }

    public func retryHistory() async {
        await reloadMarketData(for: selectedTimeframe)
    }

    public func selectTimeframe(_ timeframe: Timeframe) async {
        guard timeframe != selectedTimeframe else { return }
        selectedTimeframe = timeframe
        await reloadMarketData(for: timeframe)
    }

    public func reconnectStream() {
        startMarketStream(for: selectedTimeframe)
    }

    public func stopStream() {
        streamTaskBox.cancel()
    }

    // MARK: - Order Entry & Account Actions

    public func selectPercentage(_ fraction: Decimal) {
        guard fraction > 0, fraction <= 1 else { return }
        switch (orderSide, inputMode) {
        case (.buy, .usd):
            let value = (wallet.usdBalance * fraction).roundedUSD(mode: .down)
            amountText = TradingFormatters.formatInputNumber(value, maxFractionDigits: 2)
        case (.buy, .btc):
            guard let price = livePriceUSD, price > 0 else { return }
            let maxBTC = (wallet.usdBalance / price).roundedBTC(mode: .down)
            let value = (maxBTC * fraction).roundedBTC(mode: .down)
            amountText = TradingFormatters.formatInputNumber(value, maxFractionDigits: 8)
        case (.sell, .btc):
            let value = (wallet.btcBalance * fraction).roundedBTC(mode: .down)
            amountText = TradingFormatters.formatInputNumber(value, maxFractionDigits: 8)
        case (.sell, .usd):
            guard let price = livePriceUSD, price > 0 else { return }
            let maxUSD = (wallet.btcBalance * price).roundedUSD(mode: .down)
            let value = (maxUSD * fraction).roundedUSD(mode: .down)
            amountText = TradingFormatters.formatInputNumber(value, maxFractionDigits: 2)
        }
    }

    public func submitOrder() async {
        if let persistenceErrorMessage {
            orderFeedback = .error(persistenceErrorMessage)
            return
        }
        guard connectionState.isLive, let price = livePriceUSD, price > 0 else {
            orderFeedback = .error("Live WebSocket price unavailable.")
            return
        }
        guard let amount = parsedAmount else {
            orderFeedback = .error("Enter a valid positive amount.")
            return
        }

        let quantity: OrderQuantity = inputMode == .usd ? .usd(amount) : .btc(amount)
        isSubmittingOrder = true
        defer { isSubmittingOrder = false }

        do {
            let result = try await tradingEngine.executeOrder(
                side: orderSide,
                quantity: quantity,
                livePriceUSD: price
            )
            wallet = result.wallet
            trades = [result.trade] + trades
            amountText = ""
            let verb = result.trade.side == .buy ? "Bought" : "Sold"
            let summary = "\(verb) \(TradingFormatters.formatBTC(result.trade.btcQuantity)) @ \(TradingFormatters.formatUSD(result.trade.executionPriceUSD))"
            orderFeedback = .success(summary)
        } catch let error as TradingEngineError {
            orderFeedback = .error(Self.describe(error))
        } catch {
            orderFeedback = .error("Could not save trade locally.")
        }
    }

    public func resetAccount() async {
        if let persistenceErrorMessage {
            orderFeedback = .error(persistenceErrorMessage)
            return
        }
        do {
            let reset = try await tradingEngine.resetAccount()
            wallet = reset.wallet
            trades = reset.trades
            amountText = ""
            orderFeedback = .success("Paper account reset to $10,000.00 USD.")
        } catch {
            orderFeedback = .error("Failed to reset account.")
        }
    }

    // MARK: - Private Helpers

    private func loadPersistedAccount() async {
        do {
            let state = try await tradingEngine.loadState()
            wallet = state.wallet
            trades = state.trades
        } catch {
            orderFeedback = .error("Failed to load local wallet history.")
        }
    }

    private func reloadMarketData(for timeframe: Timeframe) async {
        isLoadingHistory = true
        historyErrorMessage = nil
        startMarketStream(for: timeframe)

        do {
            let loaded = try await klineLoader.loadKlines(
                symbol: symbol,
                interval: timeframe,
                limit: historyLimit
            )
            candles = loaded
            if livePriceUSD == nil {
                livePriceUSD = loaded.last?.close
            }
        } catch let error as KlineLoadFailure {
            historyErrorMessage = Self.describe(error)
        } catch {
            historyErrorMessage = "Unable to load historical BTC/USD candles. Check your connection."
        }
        isLoadingHistory = false
    }

    private func startMarketStream(for timeframe: Timeframe) {
        connectionState = .connecting
        let stream = marketStream.streamKlines(symbol: symbol, interval: timeframe)
        let task = Task { [weak self] in
            for await event in stream {
                guard !Task.isCancelled, let self else { break }
                self.handle(event)
            }
        }
        streamTaskBox.replace(with: task)
    }

    private func handle(_ event: MarketStreamEvent) {
        switch event {
        case .stateChanged(let state):
            connectionState = state
        case .tick(let tick):
            if let current = livePriceUSD {
                previousPriceUSD = current
                if tick.price > current {
                    priceDirection = .up
                } else if tick.price < current {
                    priceDirection = .down
                } else {
                    priceDirection = .neutral
                }
            }
            livePriceUSD = tick.price
            mergeLiveCandle(tick.candle)
        }
    }

    private func mergeLiveCandle(_ candle: Candle) {
        if let lastIndex = candles.indices.last {
            if candles[lastIndex].openTime == candle.openTime {
                candles[lastIndex] = candle
                return
            } else if candle.openTime > candles[lastIndex].openTime {
                candles.append(candle)
                if candles.count > historyLimit {
                    candles.removeFirst(candles.count - historyLimit)
                }
                return
            }
        } else {
            candles = [candle]
        }
    }

    private static func describe(_ error: KlineLoadFailure) -> String {
        switch error {
        case .invalidRequest:
            return "Historical BTC/USD candles could not be requested."
        case .connectivity:
            return "No connection. Historical BTC/USD candles could not be loaded."
        case .invalidData:
            return "Historical BTC/USD candles were unreadable."
        case .unacceptableStatus(429):
            return "Binance rate limit reached. Try again shortly."
        case .unacceptableStatus(451):
            return "Market data is unavailable in this region."
        case .unacceptableStatus(let code) where (500...599).contains(code):
            return "Binance market data is temporarily unavailable."
        case .unacceptableStatus(let code):
            return "Historical BTC/USD candles could not be loaded (HTTP \(code))."
        }
    }

    private static func describe(_ error: TradingEngineError) -> String {
        switch error {
        case .invalidOrderAmount: return "Enter a valid positive amount."
        case .invalidMarketPrice: return "Live market price is unavailable."
        case .orderAmountTooSmall: return "Order amount is below minimum precision."
        case .insufficientUSDBalance: return "Insufficient USD balance."
        case .insufficientBTCBalance: return "Insufficient BTC balance."
        }
    }
}

private final class StreamTaskBox: @unchecked Sendable {
    private let lock = NSLock()
    private var task: Task<Void, Never>?

    func replace(with newTask: Task<Void, Never>) {
        let previous: Task<Void, Never>? = lock.withLock {
            let old = task
            task = newTask
            return old
        }
        previous?.cancel()
    }

    func cancel() {
        let current: Task<Void, Never>? = lock.withLock {
            let old = task
            task = nil
            return old
        }
        current?.cancel()
    }
}
