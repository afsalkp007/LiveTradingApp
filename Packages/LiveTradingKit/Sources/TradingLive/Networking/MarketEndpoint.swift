import Foundation

/// Builds REST and WebSocket endpoint URLs for public market data routes.
public enum MarketEndpoint {
    case klines(symbol: String, interval: Timeframe, limit: Int)
    case liveKlineStream(symbol: String, interval: Timeframe)

    public func url(baseURL: URL) -> URL {
        switch self {
        case let .klines(symbol, interval, limit):
            var components = URLComponents()
            components.scheme = baseURL.scheme
            components.host = baseURL.host
            components.port = baseURL.port
            components.path = normalizedBasePath(baseURL.path) + "/api/v3/klines"
            components.queryItems = [
                URLQueryItem(name: "symbol", value: symbol.uppercased()),
                URLQueryItem(name: "interval", value: interval.rawValue),
                URLQueryItem(name: "limit", value: String(limit))
            ]
            return components.url!

        case let .liveKlineStream(symbol, interval):
            return baseURL.appendingPathComponent("\(symbol.lowercased())@kline_\(interval.rawValue)")
        }
    }

    private func normalizedBasePath(_ path: String) -> String {
        guard !path.isEmpty, path != "/" else { return "" }
        return path.hasSuffix("/") ? String(path.dropLast()) : path
    }
}

