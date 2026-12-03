import Foundation

/// Supported Binance K-Line intervals for BTC/USDT spot market data.
public enum Timeframe: String, CaseIterable, Codable, Sendable, Identifiable {
    case oneMinute = "1m"
    case fiveMinutes = "5m"
    case fifteenMinutes = "15m"
    case oneHour = "1h"
    case fourHours = "4h"
    case oneDay = "1d"

    public var id: String { rawValue }

    public var displayTitle: String {
        switch self {
        case .oneMinute: return "1m"
        case .fiveMinutes: return "5m"
        case .fifteenMinutes: return "15m"
        case .oneHour: return "1H"
        case .fourHours: return "4H"
        case .oneDay: return "1D"
        }
    }
}

/// OHLCV candlestick bar for a single time interval.
public struct Candle: Equatable, Hashable, Sendable, Identifiable {
    public var id: Date { openTime }

    public let openTime: Date
    public let closeTime: Date
    public let open: Decimal
    public let high: Decimal
    public let low: Decimal
    public let close: Decimal
    public let volume: Decimal
    public let isClosed: Bool

    public init(
        openTime: Date,
        closeTime: Date,
        open: Decimal,
        high: Decimal,
        low: Decimal,
        close: Decimal,
        volume: Decimal,
        isClosed: Bool
    ) {
        self.openTime = openTime
        self.closeTime = closeTime
        self.open = open
        self.high = high
        self.low = low
        self.close = close
        self.volume = volume
        self.isClosed = isClosed
    }
}

/// Live WebSocket stream connection lifecycle state.
public enum StreamConnectionState: Equatable, Sendable {
    case disconnected
    case connecting
    case connected
    case reconnecting(attempt: Int)
    case failed(String)

    public var isLive: Bool {
        if case .connected = self { return true }
        return false
    }
}

/// Real-time candle and price update received from the WebSocket stream.
public struct MarketTick: Equatable, Sendable {
    public let price: Decimal
    public let candle: Candle
    public let receivedAt: Date

    public init(price: Decimal, candle: Candle, receivedAt: Date) {
        self.price = price
        self.candle = candle
        self.receivedAt = receivedAt
    }
}

/// Events emitted by `LiveMarketStream`.
public enum MarketStreamEvent: Equatable, Sendable {
    case stateChanged(StreamConnectionState)
    case tick(MarketTick)
}

