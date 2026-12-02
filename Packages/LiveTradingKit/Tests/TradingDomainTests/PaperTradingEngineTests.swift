import XCTest
@testable import TradingDomain

final class PaperTradingEngineTests: XCTestCase {

    // MARK: - Initial State & Persistence Loading

    func test_loadPortfolio_whenStoreIsEmpty_persistsDefaultWalletAndEmptyLedger() async throws {
        let store = TradingStoreSpy()
        let sut = makeSUT(store: store)

        let state = try await sut.loadState()

        XCTAssertEqual(state.wallet, WalletBalance(usdBalance: 10_000, btcBalance: 0))
        XCTAssertEqual(state.trades, [])
        let persisted = try await store.loadAccountState()
        XCTAssertEqual(persisted, state)
        let resetCount = await store.resetCount
        XCTAssertEqual(resetCount, 1)
    }

    func test_loadPortfolio_whenStoreHasPersistedState_returnsPersistedWalletAndChronologicalTrades() async throws {
        let older = ExecutedTrade(
            id: UUID(),
            side: .buy,
            btcQuantity: Decimal(string: "0.05")!,
            executionPriceUSD: 80_000,
            usdTotal: 4_000,
            executedAt: Date(timeIntervalSince1970: 1_000)
        )
        let newer = ExecutedTrade(
            id: UUID(),
            side: .sell,
            btcQuantity: Decimal(string: "0.02")!,
            executionPriceUSD: 90_000,
            usdTotal: 1_800,
            executedAt: Date(timeIntervalSince1970: 2_000)
        )
        let persisted = TradingAccountState(
            wallet: WalletBalance(usdBalance: 7_800, btcBalance: Decimal(string: "0.03")!),
            trades: [older, newer]
        )
        let store = TradingStoreSpy(initialState: persisted)
        let sut = makeSUT(store: store)

        let state = try await sut.loadState()

        XCTAssertEqual(state.wallet, persisted.wallet)
        XCTAssertEqual(state.trades, [newer, older])
    }

    // MARK: - Buy Market Orders

    func test_executeBuyWithUSDAmount_deductsUSDAddsBTCAndPersistsTrade() async throws {
        let store = TradingStoreSpy()
        let fixedDate = Date(timeIntervalSince1970: 5_000)
        let sut = makeSUT(store: store, now: { fixedDate })

        let result = try await sut.executeOrder(
            side: .buy,
            quantity: .usd(2_500),
            livePriceUSD: 100_000
        )

        XCTAssertEqual(result.wallet.usdBalance, 7_500)
        XCTAssertEqual(result.wallet.btcBalance, Decimal(string: "0.025")!)
        XCTAssertEqual(result.trade.side, .buy)
        XCTAssertEqual(result.trade.btcQuantity, Decimal(string: "0.025")!)
        XCTAssertEqual(result.trade.executionPriceUSD, 100_000)
        XCTAssertEqual(result.trade.usdTotal, 2_500)
        XCTAssertEqual(result.trade.executedAt, fixedDate)
        let savedCount = await store.savedExecutions.count
        XCTAssertEqual(savedCount, 1)
    }

    func test_executeBuyWithBTCAmount_computesUSDTotalAndPersists() async throws {
        let store = TradingStoreSpy()
        let sut = makeSUT(store: store)

        let result = try await sut.executeOrder(
            side: .buy,
            quantity: .btc(Decimal(string: "0.1")!),
            livePriceUSD: 95_000
        )

        XCTAssertEqual(result.wallet.usdBalance, 500)
        XCTAssertEqual(result.wallet.btcBalance, Decimal(string: "0.1")!)
        XCTAssertEqual(result.trade.usdTotal, 9_500)
    }

    func test_executeBuy_whenInsufficientUSD_throwsAndDoesNotMutateStore() async {
        let store = TradingStoreSpy()
        let sut = makeSUT(store: store)

        do {
            _ = try await sut.executeOrder(side: .buy, quantity: .usd(10_000.01), livePriceUSD: 90_000)
            XCTFail("Expected insufficient USD balance error")
        } catch let error as TradingEngineError {
            XCTAssertEqual(error, .insufficientUSDBalance)
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
        let isSavedEmpty = await store.savedExecutions.isEmpty
        XCTAssertTrue(isSavedEmpty)
    }

    // MARK: - Sell Market Orders

    func test_executeSellWithBTCAmount_deductsBTCAddsUSDAndPersistsTrade() async throws {
        let initial = TradingAccountState(
            wallet: WalletBalance(usdBalance: 1_000, btcBalance: Decimal(string: "0.25")!),
            trades: []
        )
        let store = TradingStoreSpy(initialState: initial)
        let sut = makeSUT(store: store)

        let result = try await sut.executeOrder(
            side: .sell,
            quantity: .btc(Decimal(string: "0.1")!),
            livePriceUSD: 92_000
        )

        XCTAssertEqual(result.wallet.usdBalance, 10_200)
        XCTAssertEqual(result.wallet.btcBalance, Decimal(string: "0.15")!)
        XCTAssertEqual(result.trade.side, .sell)
        XCTAssertEqual(result.trade.usdTotal, 9_200)
        let savedCount = await store.savedExecutions.count
        XCTAssertEqual(savedCount, 1)
    }

    func test_executeSellWithUSDAmount_deductsEquivalentBTCAndAddsUSD() async throws {
        let initial = TradingAccountState(
            wallet: WalletBalance(usdBalance: 0, btcBalance: Decimal(string: "0.5")!),
            trades: []
        )
        let store = TradingStoreSpy(initialState: initial)
        let sut = makeSUT(store: store)

        let result = try await sut.executeOrder(
            side: .sell,
            quantity: .usd(4_500),
            livePriceUSD: 90_000
        )

        XCTAssertEqual(result.wallet.btcBalance, Decimal(string: "0.45")!)
        XCTAssertEqual(result.wallet.usdBalance, 4_500)
        XCTAssertEqual(result.trade.btcQuantity, Decimal(string: "0.05")!)
    }

    func test_executeSell_whenInsufficientBTC_throwsAndDoesNotMutateStore() async {
        let store = TradingStoreSpy()
        let sut = makeSUT(store: store)

        do {
            _ = try await sut.executeOrder(side: .sell, quantity: .btc(Decimal(string: "0.01")!), livePriceUSD: 90_000)
            XCTFail("Expected insufficient BTC balance error")
        } catch let error as TradingEngineError {
            XCTAssertEqual(error, .insufficientBTCBalance)
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
        let isSavedEmpty = await store.savedExecutions.isEmpty
        XCTAssertTrue(isSavedEmpty)
    }

    // MARK: - Validation & Edge Cases

    func test_executeOrder_withZeroOrNegativeAmount_throwsInvalidAmount() async {
        let store = TradingStoreSpy()
        let sut = makeSUT(store: store)

        for amount in [Decimal(0), Decimal(-10)] {
            do {
                _ = try await sut.executeOrder(side: .buy, quantity: .usd(amount), livePriceUSD: 90_000)
                XCTFail("Expected invalidOrderAmount for \(amount)")
            } catch let error as TradingEngineError {
                XCTAssertEqual(error, .invalidOrderAmount)
            } catch {
                XCTFail("Unexpected error: \(error)")
            }
        }
    }

    func test_executeOrder_withInvalidLivePrice_throwsInvalidMarketPrice() async {
        let store = TradingStoreSpy()
        let sut = makeSUT(store: store)

        do {
            _ = try await sut.executeOrder(side: .buy, quantity: .usd(100), livePriceUSD: 0)
            XCTFail("Expected invalidMarketPrice")
        } catch let error as TradingEngineError {
            XCTAssertEqual(error, .invalidMarketPrice)
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
    }

    func test_executeOrder_whenDustRoundsToZeroBTC_throwsOrderTooSmall() async {
        let store = TradingStoreSpy()
        let sut = makeSUT(store: store)

        do {
            _ = try await sut.executeOrder(
                side: .buy,
                quantity: .usd(Decimal(string: "0.0001")!),
                livePriceUSD: 100_000
            )
            XCTFail("Expected orderAmountTooSmall")
        } catch let error as TradingEngineError {
            XCTAssertEqual(error, .orderAmountTooSmall)
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
    }

    func test_executeOrder_whenStoreFails_propagatesError() async {
        let store = TradingStoreSpy(saveError: NSError(domain: "test", code: 1))
        let sut = makeSUT(store: store)

        do {
            _ = try await sut.executeOrder(side: .buy, quantity: .usd(100), livePriceUSD: 90_000)
            XCTFail("Expected store error")
        } catch {
            XCTAssertEqual((error as NSError).domain, "test")
        }
    }

    // MARK: - Portfolio Valuation & Reset

    func test_portfolioSummary_computesDynamicBTCValuationTotalAndPnL() {
        let wallet = WalletBalance(usdBalance: 5_000, btcBalance: Decimal(string: "0.1")!)
        let summary = PaperTradingEngine.portfolioSummary(for: wallet, livePriceUSD: 100_000)

        XCTAssertEqual(summary.usdBalance, 5_000)
        XCTAssertEqual(summary.btcBalance, Decimal(string: "0.1")!)
        XCTAssertEqual(summary.btcValuationUSD, 10_000)
        XCTAssertEqual(summary.totalValueUSD, 15_000)
        XCTAssertEqual(summary.netPnLUSD, 5_000)
        XCTAssertEqual(summary.netPnLPercent, 50)
    }

    func test_resetAccount_restoresInitialBalanceAndClearsLedger() async throws {
        let initial = TradingAccountState(
            wallet: WalletBalance(usdBalance: 2_000, btcBalance: Decimal(string: "0.5")!),
            trades: [
                ExecutedTrade(
                    id: UUID(),
                    side: .buy,
                    btcQuantity: Decimal(string: "0.5")!,
                    executionPriceUSD: 16_000,
                    usdTotal: 8_000,
                    executedAt: Date()
                )
            ]
        )
        let store = TradingStoreSpy(initialState: initial)
        let sut = makeSUT(store: store)

        let resetState = try await sut.resetAccount()

        XCTAssertEqual(resetState.wallet, WalletBalance.initial)
        XCTAssertTrue(resetState.trades.isEmpty)
        let resetCount = await store.resetCount
        XCTAssertEqual(resetCount, 1)
    }

    // MARK: - Helpers

    private func makeSUT(
        store: TradingStoreSpy,
        now: @escaping @Sendable () -> Date = { Date() }
    ) -> PaperTradingEngine {
        PaperTradingEngine(store: store, now: now)
    }
}

private actor TradingStoreSpy: TradingStore {
    private var state: TradingAccountState?
    private let saveError: Error?
    private(set) var savedExecutions: [(WalletBalance, ExecutedTrade)] = []
    private(set) var resetCount = 0

    init(initialState: TradingAccountState? = nil, saveError: Error? = nil) {
        self.state = initialState
        self.saveError = saveError
    }

    func loadAccountState() async throws -> TradingAccountState? {
        state
    }

    func saveTradeExecution(wallet: WalletBalance, trade: ExecutedTrade) async throws {
        if let saveError { throw saveError }
        savedExecutions.append((wallet, trade))
        let existingTrades = state?.trades ?? []
        state = TradingAccountState(wallet: wallet, trades: [trade] + existingTrades)
    }

    func resetAccount(initialWallet: WalletBalance) async throws {
        resetCount += 1
        state = TradingAccountState(wallet: initialWallet, trades: [])
    }
}
