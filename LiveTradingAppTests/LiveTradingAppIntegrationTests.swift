import Foundation
import TradingDomain
import TradingPersistence
import TradingPresentation
import XCTest
@testable import LiveTradingApp

@MainActor
final class LiveTradingAppIntegrationTests: XCTestCase {

    func test_endToEndPaperTradingAndRestartPersistence() async throws {
        let storeURL = makeTemporaryStoreURL()
        defer { cleanupStoreFiles(at: storeURL) }

        let candle = Candle(
            openTime: Date(timeIntervalSince1970: 1_700_000_000),
            closeTime: Date(timeIntervalSince1970: 1_700_000_059),
            open: 95_000,
            high: 96_500,
            low: 94_800,
            close: 96_000,
            volume: 20,
            isClosed: true
        )
        let loader = IntegrationKlineLoaderStub(candles: [candle])
        let stream = IntegrationMarketStreamStub()

        // First app launch session
        let firstVM = AppComposer.makeTerminalViewModel(
            storeURL: storeURL,
            klineLoader: loader,
            marketStream: stream
        )
        await firstVM.start()
        stream.send(.stateChanged(.connected))
        stream.send(.tick(MarketTick(price: 100_000, candle: candle, receivedAt: Date())))
        await waitUntil { firstVM.canSubmitOrder || firstVM.connectionState.isLive }

        // Execute offline Buy ($4,000 -> 0.04 BTC @ $100,000)
        firstVM.orderSide = .buy
        firstVM.inputMode = .usd
        firstVM.amountText = "4000"
        await firstVM.submitOrder()

        XCTAssertEqual(firstVM.wallet.usdBalance, 6_000)
        XCTAssertEqual(firstVM.wallet.btcBalance, Decimal(string: "0.04")!)
        XCTAssertEqual(firstVM.trades.count, 1)

        // Simulate app restart with fresh ViewModel, PaperTradingEngine, and SwiftDataTradingStore
        let secondStream = IntegrationMarketStreamStub()
        let restartedVM = AppComposer.makeTerminalViewModel(
            storeURL: storeURL,
            klineLoader: loader,
            marketStream: secondStream
        )
        await restartedVM.start()
        secondStream.send(.stateChanged(.connected))
        secondStream.send(.tick(MarketTick(price: 110_000, candle: candle, receivedAt: Date())))
        await waitUntil { restartedVM.livePriceUSD == 110_000 }

        XCTAssertEqual(restartedVM.wallet.usdBalance, 6_000)
        XCTAssertEqual(restartedVM.wallet.btcBalance, Decimal(string: "0.04")!)
        XCTAssertEqual(restartedVM.trades.count, 1)
        XCTAssertEqual(restartedVM.trades.first?.executionPriceUSD, 100_000)
        // Dynamic total portfolio value: $6,000 + 0.04 * $110,000 = $10,400.00
        XCTAssertEqual(restartedVM.portfolio.totalValueUSD, 10_400)
    }

    func test_appComposer_buildsDefaultInMemoryRootViewWithoutCrashing() {
        let view = AppComposer.makeRootView(inMemory: true)
        XCTAssertNotNil(view)
    }

    func test_appComposer_whenStoreFailsToOpen_surfacesErrorAndBlocksOrders() async {
        let loader = IntegrationKlineLoaderStub(candles: [])
        let stream = IntegrationMarketStreamStub()

        let vm = AppComposer.makeTerminalViewModel(
            klineLoader: loader,
            marketStream: stream,
            makeStore: { throw NSError(domain: "swiftdata", code: 1) }
        )
        await vm.start()
        stream.send(.stateChanged(.connected))
        await waitUntil { vm.connectionState.isLive }
        vm.amountText = "100"

        XCTAssertEqual(vm.persistenceErrorMessage, AppComposer.persistenceFailureMessage)
        XCTAssertFalse(vm.canSubmitOrder)

        await vm.submitOrder()
        XCTAssertEqual(vm.orderFeedback, .error(AppComposer.persistenceFailureMessage))
        XCTAssertTrue(vm.trades.isEmpty)
    }

    // MARK: - Helpers

    private func waitUntil(_ condition: () -> Bool) async {
        for _ in 0..<50 {
            if condition() { return }
            try? await Task.sleep(for: .milliseconds(10))
        }
    }

    private func makeTemporaryStoreURL() -> URL {
        FileManager.default.temporaryDirectory
            .appendingPathComponent("LiveTradingAppIntegration-\(UUID().uuidString)")
            .appendingPathExtension("sqlite")
    }

    private func cleanupStoreFiles(at url: URL) {
        let fm = FileManager.default
        for suffix in ["", "-wal", "-shm"] {
            try? fm.removeItem(atPath: url.path + suffix)
        }
    }
}

private final class IntegrationKlineLoaderStub: KlineLoader, @unchecked Sendable {
    private let candles: [Candle]

    init(candles: [Candle]) {
        self.candles = candles
    }

    func loadKlines(symbol: String, interval: Timeframe, limit: Int) async throws -> [Candle] {
        candles
    }
}

private final class IntegrationMarketStreamStub: LiveMarketStream, @unchecked Sendable {
    private var continuation: AsyncStream<MarketStreamEvent>.Continuation?

    func streamKlines(symbol: String, interval: Timeframe) -> AsyncStream<MarketStreamEvent> {
        AsyncStream { continuation in
            self.continuation = continuation
        }
    }

    func send(_ event: MarketStreamEvent) {
        continuation?.yield(event)
    }
}

