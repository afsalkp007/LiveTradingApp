import Foundation
import TradingLive
import XCTest

final class TradingCacheIntegrationTests: XCTestCase {

    func test_loadState_onEmptyCache_seedsAndPersistsDefaultWalletAcrossSeparateInstances() async throws {
        let storeURL = makeTemporaryStoreURL()
        defer { cleanupStoreFiles(at: storeURL) }

        let engineToSeed = makeEngine(storeURL: storeURL)
        let seededState = try await engineToSeed.loadState()
        XCTAssertEqual(seededState.wallet, .initial)
        XCTAssertTrue(seededState.trades.isEmpty)

        // Fresh store + engine pointing to the same SQLite database must read the seeded wallet directly from disk
        let separateStore = try SwiftDataTradingStore(storeURL: storeURL)
        let rawPersistedState = try await separateStore.loadAccountState()
        XCTAssertEqual(rawPersistedState?.wallet, .initial)
        XCTAssertEqual(rawPersistedState?.trades, [])
    }

    func test_executeOrder_persistsWalletAndChronologicalTradesAcrossSeparateInstances() async throws {
        let storeURL = makeTemporaryStoreURL()
        defer { cleanupStoreFiles(at: storeURL) }

        let firstEngine = makeEngine(storeURL: storeURL)
        _ = try await firstEngine.loadState()

        let buyResult = try await firstEngine.executeOrder(
            side: .buy,
            quantity: .usd(Decimal(string: "4873.61")!),
            livePriceUSD: Decimal(string: "95123.45")!
        )

        let secondEngine = makeEngine(storeURL: storeURL)
        let sellResult = try await secondEngine.executeOrder(
            side: .sell,
            quantity: .btc(Decimal(string: "0.01123456")!),
            livePriceUSD: Decimal(string: "96000.00")!
        )

        let reloadEngine = makeEngine(storeURL: storeURL)
        let loaded = try await reloadEngine.loadState()

        XCTAssertEqual(loaded.wallet, sellResult.wallet)
        XCTAssertEqual(loaded.trades, [sellResult.trade, buyResult.trade])
    }

    func test_resetAccount_restoresInitialBalanceAndClearsLedgerAcrossSeparateInstances() async throws {
        let storeURL = makeTemporaryStoreURL()
        defer { cleanupStoreFiles(at: storeURL) }

        let tradeEngine = makeEngine(storeURL: storeURL)
        _ = try await tradeEngine.executeOrder(
            side: .buy,
            quantity: .usd(2_500),
            livePriceUSD: 100_000
        )

        let resetEngine = makeEngine(storeURL: storeURL)
        let resetState = try await resetEngine.resetAccount()
        XCTAssertEqual(resetState.wallet, .initial)
        XCTAssertTrue(resetState.trades.isEmpty)

        let verifyEngine = makeEngine(storeURL: storeURL)
        let persistedAfterReset = try await verifyEngine.loadState()
        XCTAssertEqual(persistedAfterReset.wallet, .initial)
        XCTAssertTrue(persistedAfterReset.trades.isEmpty)
    }

    func test_swiftDataStore_preservesSatoshiAndCentPrecisionAcrossReinstantiation() async throws {
        let storeURL = makeTemporaryStoreURL()
        defer { cleanupStoreFiles(at: storeURL) }

        let storeToSave = try SwiftDataTradingStore(storeURL: storeURL)
        let trade = ExecutedTrade(
            id: UUID(),
            side: .buy,
            btcQuantity: Decimal(string: "0.05123456")!,
            executionPriceUSD: Decimal(string: "95123.45")!,
            usdTotal: Decimal(string: "4873.61")!,
            executedAt: Date(timeIntervalSince1970: 1_700_000_000)
        )
        let wallet = WalletBalance(
            usdBalance: Decimal(string: "5126.39")!,
            btcBalance: Decimal(string: "0.05123456")!
        )

        try await storeToSave.saveTradeExecution(wallet: wallet, trade: trade)

        let storeToLoad = try SwiftDataTradingStore(storeURL: storeURL)
        let loaded = try await storeToLoad.loadAccountState()

        XCTAssertEqual(loaded?.wallet, wallet)
        XCTAssertEqual(loaded?.trades, [trade])
    }

    // MARK: - Helpers

    private func makeEngine(
        storeURL: URL,
        file: StaticString = #filePath,
        line: UInt = #line
    ) -> PaperTradingEngine {
        do {
            let store = try SwiftDataTradingStore(storeURL: storeURL)
            let engine = PaperTradingEngine(store: store)
            trackForMemoryLeaks(store, file: file, line: line)
            trackForMemoryLeaks(engine, file: file, line: line)
            return engine
        } catch {
            XCTFail("Failed to instantiate SwiftDataTradingStore: \(error)", file: file, line: line)
            return PaperTradingEngine(store: InMemoryTradingStore())
        }
    }

    private func trackForMemoryLeaks(
        _ instance: AnyObject,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        addTeardownBlock { [weak instance] in
            XCTAssertNil(
                instance,
                "Instance should have been deallocated. Potential memory leak.",
                file: file,
                line: line
            )
        }
    }

    private func makeTemporaryStoreURL() -> URL {
        FileManager.default.temporaryDirectory
            .appendingPathComponent("TradingCacheIntegrationTests-\(UUID().uuidString)")
            .appendingPathExtension("sqlite")
    }

    private func cleanupStoreFiles(at url: URL) {
        let fm = FileManager.default
        for suffix in ["", "-wal", "-shm"] {
            try? fm.removeItem(atPath: url.path + suffix)
        }
    }
}

