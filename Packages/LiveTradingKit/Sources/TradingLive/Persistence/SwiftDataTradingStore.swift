import Foundation
import SwiftData

/// Locale-independent decimal text for on-device balances and trade amounts.
enum POSIXDecimal {
    private static let locale = Locale(identifier: "en_US_POSIX")

    static func encode(_ value: Decimal) -> String {
        var decimal = value
        return NSDecimalString(&decimal, locale)
    }

    static func decode(_ raw: String) -> Decimal? {
        Decimal(string: raw, locale: locale)
    }
}

@Model
final class WalletRecord {
    @Attribute(.unique) var key: String
    var usdBalanceString: String
    var btcBalanceString: String
    var updatedAt: Date

    init(key: String = "primary", usdBalance: Decimal, btcBalance: Decimal, updatedAt: Date = Date()) {
        self.key = key
        self.usdBalanceString = POSIXDecimal.encode(usdBalance)
        self.btcBalanceString = POSIXDecimal.encode(btcBalance)
        self.updatedAt = updatedAt
    }

    func toDomain() -> WalletBalance? {
        guard let usd = POSIXDecimal.decode(usdBalanceString),
              let btc = POSIXDecimal.decode(btcBalanceString) else {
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
        self.btcQuantityString = POSIXDecimal.encode(trade.btcQuantity)
        self.executionPriceUSDString = POSIXDecimal.encode(trade.executionPriceUSD)
        self.usdTotalString = POSIXDecimal.encode(trade.usdTotal)
        self.executedAt = trade.executedAt
    }

    func toDomain() -> ExecutedTrade? {
        guard let side = TradeSide(rawValue: sideRaw),
              let btcQty = POSIXDecimal.decode(btcQuantityString),
              let price = POSIXDecimal.decode(executionPriceUSDString),
              let total = POSIXDecimal.decode(usdTotalString) else {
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
            try FileManager.default.createDirectory(
                at: storeURL.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            configuration = ModelConfiguration(schema: schema, url: storeURL)
        } else {
            if let appSupportURL = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first {
                try FileManager.default.createDirectory(at: appSupportURL, withIntermediateDirectories: true)
            }
            configuration = ModelConfiguration(schema: schema)
        }
        self.container = try ModelContainer(for: schema, configurations: [configuration])
    }

    public func loadAccountState() async throws -> TradingAccountState? {
        let context = ModelContext(container)
        let walletRecords = try context.fetch(FetchDescriptor<WalletRecord>())
        guard let wallet = walletRecords.first(where: { $0.key == "primary" })?.toDomain() else {
            return nil
        }

        let trades = try context.fetch(FetchDescriptor<TradeRecord>())
            .compactMap { $0.toDomain() }
            .sorted { $0.executedAt > $1.executedAt }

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
        let records = try context.fetch(FetchDescriptor<WalletRecord>())
        if let existing = records.first(where: { $0.key == "primary" }) {
            existing.usdBalanceString = POSIXDecimal.encode(wallet.usdBalance)
            existing.btcBalanceString = POSIXDecimal.encode(wallet.btcBalance)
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

