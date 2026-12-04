import Foundation

/// Decorator that retries transient `KlineLoader` failures using exponential backoff.
public final class RetryingKlineLoader: KlineLoader {
    private let decoratee: KlineLoader
    private let maxAttempts: Int
    private let retryDelay: @Sendable (Int) -> Duration
    private let clock: any Clock<Duration>

    public init(
        decoratee: KlineLoader,
        maxAttempts: Int = 3,
        retryDelay: @escaping @Sendable (Int) -> Duration = { attempt in
            .seconds(min(8, 1 << max(0, attempt - 1)))
        },
        clock: any Clock<Duration> = ContinuousClock()
    ) {
        self.decoratee = decoratee
        self.maxAttempts = max(1, maxAttempts)
        self.retryDelay = retryDelay
        self.clock = clock
    }

    public func loadKlines(symbol: String, interval: Timeframe, limit: Int) async throws -> [Candle] {
        var attempt = 0
        while true {
            do {
                return try await decoratee.loadKlines(symbol: symbol, interval: interval, limit: limit)
            } catch is CancellationError {
                throw CancellationError()
            } catch {
                attempt += 1
                guard Self.shouldRetry(error), attempt < maxAttempts else {
                    throw error
                }
                let delay = retryDelay(attempt)
                if delay > .zero {
                    try await clock.sleep(for: delay)
                }
            }
        }
    }

    private static func shouldRetry(_ error: Error) -> Bool {
        guard let failure = error as? KlineLoadFailure else {
            return true
        }
        switch failure {
        case .connectivity, .unacceptableStatus(429), .unacceptableStatus(500...599):
            return true
        case .invalidRequest, .invalidData, .unacceptableStatus:
            return false
        }
    }
}

