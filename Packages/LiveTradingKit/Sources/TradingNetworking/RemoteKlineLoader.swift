import Foundation
import TradingDomain

/// Maps Binance `/api/v3/klines` REST payloads into domain `Candle` models.
public enum BinanceKlineMapper {
    public static func map(_ data: Data, from response: HTTPURLResponse) throws -> [Candle] {
        guard response.statusCode == 200 else {
            throw KlineLoadFailure.unacceptableStatus(response.statusCode)
        }

        let rawObject: Any
        do {
            rawObject = try JSONSerialization.jsonObject(with: data)
        } catch {
            throw KlineLoadFailure.invalidData
        }

        guard let rows = rawObject as? [[Any]] else {
            throw KlineLoadFailure.invalidData
        }

        let candles = try rows.map { row in
            guard row.count >= 7,
                  let openTimeMs = numericInt64(row[0]),
                  let openString = row[1] as? String,
                  let highString = row[2] as? String,
                  let lowString = row[3] as? String,
                  let closeString = row[4] as? String,
                  let volumeString = row[5] as? String,
                  let closeTimeMs = numericInt64(row[6]),
                  let open = Decimal(string: openString),
                  let high = Decimal(string: highString),
                  let low = Decimal(string: lowString),
                  let close = Decimal(string: closeString),
                  let volume = Decimal(string: volumeString)
            else {
                throw KlineLoadFailure.invalidData
            }

            return Candle(
                openTime: Date(timeIntervalSince1970: TimeInterval(openTimeMs) / 1_000),
                closeTime: Date(timeIntervalSince1970: TimeInterval(closeTimeMs) / 1_000),
                open: open,
                high: high,
                low: low,
                close: close,
                volume: volume,
                isClosed: true
            )
        }
        .sorted { $0.openTime < $1.openTime }

        let lastIndex = candles.count - 1
        return candles.enumerated().map { index, candle in
            Candle(
                openTime: candle.openTime,
                closeTime: candle.closeTime,
                open: candle.open,
                high: candle.high,
                low: candle.low,
                close: candle.close,
                volume: candle.volume,
                isClosed: index < lastIndex
            )
        }
    }

    private static func numericInt64(_ value: Any) -> Int64? {
        if let int64 = value as? Int64 { return int64 }
        if let int = value as? Int { return Int64(int) }
        if let double = value as? Double { return Int64(double) }
        return nil
    }
}

/// Fetches historical K-Line data from Binance public REST API.
public final class RemoteKlineLoader: KlineLoader {
    private let client: HTTPClient
    private let baseURL: URL
    private let maxAttempts: Int
    private let retryDelay: @Sendable (Int) -> Duration

    public init(
        client: HTTPClient,
        baseURL: URL = URL(string: "https://api.binance.com")!,
        maxAttempts: Int = 3,
        retryDelay: @escaping @Sendable (Int) -> Duration = { attempt in
            .seconds(min(8, 1 << max(0, attempt - 1)))
        }
    ) {
        self.client = client
        self.baseURL = baseURL
        self.maxAttempts = max(1, maxAttempts)
        self.retryDelay = retryDelay
    }

    public func loadKlines(symbol: String, interval: Timeframe, limit: Int) async throws -> [Candle] {
        var components = URLComponents(url: baseURL.appendingPathComponent("api/v3/klines"), resolvingAgainstBaseURL: false)
        components?.queryItems = [
            URLQueryItem(name: "symbol", value: symbol.uppercased()),
            URLQueryItem(name: "interval", value: interval.rawValue),
            URLQueryItem(name: "limit", value: String(limit))
        ]
        guard let url = components?.url else {
            throw KlineLoadFailure.invalidRequest
        }

        var attempt = 0
        while true {
            let failure: KlineLoadFailure
            do {
                let (data, response) = try await client.get(from: url)
                return try BinanceKlineMapper.map(data, from: response)
            } catch is CancellationError {
                throw CancellationError()
            } catch let error as KlineLoadFailure {
                failure = error
            } catch {
                failure = .connectivity
            }

            attempt += 1
            guard shouldRetry(failure), attempt < maxAttempts else {
                throw failure
            }
            try await Task.sleep(for: retryDelay(attempt))
        }
    }

    private func shouldRetry(_ failure: KlineLoadFailure) -> Bool {
        switch failure {
        case .connectivity, .unacceptableStatus(429), .unacceptableStatus(500...599):
            return true
        case .invalidRequest, .invalidData, .unacceptableStatus:
            return false
        }
    }
}

