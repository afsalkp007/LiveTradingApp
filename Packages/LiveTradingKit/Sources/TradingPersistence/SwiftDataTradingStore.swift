import Foundation
import SwiftData
import TradingDomain

@Model
final class WalletRecord {
    @Attribute(.unique) var key: String
    var usdBalanceString: String
    var btcBalanceString: String
    var updatedAt: Date

    init(key: String = "primary", usdBalance: Decimal, btcBalance: Decimal, updatedAt: Date = Date()) {
        self.key = key
        self.usdBalanceString = NSDecimalNumber(decimal: usdBalance).stringValue
        self.btcBalanceString = NSDecimalNumber(decimal: btcBalance).stringValue
        self.updatedAt = updatedAt
    }

    func toDomain() -> WalletBalance? {
        guard let usd = Decimal(string: usdBalanceString),
              let btc = Decimal(string: btcBalanceString) else {
            return nil
        }
        return WalletBalance(usdBalance: usd, btcBalance: btc)
    }
}

@Model
final class TradeRecord {
    @Attribute(.unique) var id: UUID
    var sideRaw: String
    var btcQuantityString: String
    var executionPriceUSDString: String
    var usdTotalString: String
    var executedAt: Date

    init(trade: ExecutedTrade) {
        self.id = trade.id
        self.sideRaw = trade.side.rawValue
        self.btcQuantityString = NSDecimalNumber(decimal: trade.btcQuantity).stringValue
        self.executionPriceUSDString = NSDecimalNumber(decimal: trade.executionPriceUSD).stringValue
        self.usdTotalString = NSDecimalNumber(decimal: trade.usdTotal).stringValue
        self.executedAt = trade.executedAt
    }

    func toDomain() -> ExecutedTrade? {
        guard let side = TradeSide(rawValue: sideRaw),
              let btcQty = Decimal(string: btcQuantityString),
              let price = Decimal(string: executionPriceUSDString),
              let total = Decimal(string: usdTotalString) else {
            return nil
        }
        return ExecutedTrade(
            id: id,
            side: side,
            btcQuantity: btcQty,
            executionPriceUSD: price,
            usdTotal: total,
            executedAt: executedAt
        )
    }
}

/// SwiftData-backed on-device persistence store for paper trading balances and trade ledger.
public actor SwiftDataTradingStore: TradingStore {
    private let container: ModelContainer

    public init(storeURL: URL? = nil, inMemoryOnly: Bool = false) throws {
        let schema = Schema([WalletRecord.self, TradeRecord.self])
        let configuration: ModelConfiguration
        if inMemoryOnly {
            configuration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
        } else if let storeURL {
            configuration = ModelConfiguration(schema: schema, url: storeURL)
        } else {
            configuration = ModelConfiguration(schema: schema)
        }
        self.container = try ModelContainer(for: schema, configurations: [configuration])
    }

    public func loadAccountState() async throws -> TradingAccountState? {
        let context = ModelContext(container)
        let walletDescriptor = FetchDescriptor<WalletRecord>(
            predicate: #Predicate { $0.key == "primary" }
        )
        let walletRecords = try context.fetch(walletDescriptor)
        guard let wallet = walletRecords.first?.toDomain() else {
            return nil
        }

        let tradeDescriptor = FetchDescriptor<TradeRecord>(
            sortBy: [SortDescriptor(\TradeRecord.executedAt, order: .reverse)]
        )
        let trades = try context.fetch(tradeDescriptor).compactMap { $0.toDomain() }

        return TradingAccountState(wallet: wallet, trades: trades)
    }

    public func saveTradeExecution(wallet: WalletBalance, trade: ExecutedTrade) async throws {
        let context = ModelContext(container)
        try upsertWallet(wallet, in: context)
        context.insert(TradeRecord(trade: trade))
        try context.save()
    }

    public func resetAccount(initialWallet: WalletBalance) async throws {
        let context = ModelContext(container)
        try upsertWallet(initialWallet, in: context)
        try context.delete(model: TradeRecord.self)
        try context.save()
    }

    private func upsertWallet(_ wallet: WalletBalance, in context: ModelContext) throws {
        let descriptor = FetchDescriptor<WalletRecord>(
            predicate: #Predicate { $0.key == "primary" }
        )
        if let existing = try context.fetch(descriptor).first {
            existing.usdBalanceString = NSDecimalNumber(decimal: wallet.usdBalance).stringValue
            existing.btcBalanceString = NSDecimalNumber(decimal: wallet.btcBalance).stringValue
            existing.updatedAt = Date()
        } else {
            context.insert(
                WalletRecord(
                    usdBalance: wallet.usdBalance,
                    btcBalance: wallet.btcBalance
                )
            )
        }
    }
}

