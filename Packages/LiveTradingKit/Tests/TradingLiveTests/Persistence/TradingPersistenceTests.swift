import XCTest
@testable import TradingLive

final class TradingPersistenceTests: XCTestCase {

    // MARK: - InMemoryTradingStore

    func test_inMemoryStore_crudAndResetLifecycle() async throws {
        let store = InMemoryTradingStore()
        try await assertTradingStoreBehavior(
            makeStore: { store },
            reopenStore: { store }
        )
    }

    func test_posixDecimal_roundTripsExactDecimalsWithDotSeparator() {
        let value = Decimal(string: "95420.12345678")!
        let encoded = POSIXDecimal.encode(value)

        XCTAssertEqual(encoded, "95420.12345678")
        XCTAssertEqual(POSIXDecimal.decode(encoded), value)
        XCTAssertNil(POSIXDecimal.decode("not-a-number"))
    }

    // MARK: - Shared Store Spec

    private func assertTradingStoreBehavior(
        makeStore: () throws -> TradingStore,
        reopenStore: () throws -> TradingStore
    ) async throws {
        let store = try makeStore()

        let initialState = try await store.loadAccountState()
        XCTAssertNil(initialState)

        let trade1 = ExecutedTrade(
            id: UUID(),
            side: .buy,
            btcQuantity: Decimal(string: "0.05123456")!,
            executionPriceUSD: Decimal(string: "95123.45")!,
            usdTotal: Decimal(string: "4873.61")!,
            executedAt: Date(timeIntervalSince1970: 1_000)
        )
        let wallet1 = WalletBalance(
            usdBalance: Decimal(string: "5126.39")!,
            btcBalance: Decimal(string: "0.05123456")!
        )
        try await store.saveTradeExecution(wallet: wallet1, trade: trade1)

        let trade2 = ExecutedTrade(
            id: UUID(),
            side: .sell,
            btcQuantity: Decimal(string: "0.01123456")!,
            executionPriceUSD: Decimal(string: "96000.00")!,
            usdTotal: Decimal(string: "1078.52")!,
            executedAt: Date(timeIntervalSince1970: 2_000)
        )
        let wallet2 = WalletBalance(
            usdBalance: Decimal(string: "6204.91")!,
            btcBalance: Decimal(string: "0.04")!
        )
        try await store.saveTradeExecution(wallet: wallet2, trade: trade2)

        let reloadedStore = try reopenStore()
        let loaded = try await reloadedStore.loadAccountState()

        XCTAssertEqual(loaded?.wallet, wallet2)
        XCTAssertEqual(loaded?.trades, [trade2, trade1])

        try await reloadedStore.resetAccount(initialWallet: .initial)
        let afterReset = try await reopenStore().loadAccountState()
        XCTAssertEqual(afterReset?.wallet, .initial)
        XCTAssertEqual(afterReset?.trades, [])
    }
}
