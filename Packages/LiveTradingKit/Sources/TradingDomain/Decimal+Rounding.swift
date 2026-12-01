import Foundation

public extension Decimal {
    /// Rounds a decimal value to a fixed number of fractional digits.
    func rounded(scale: Int, mode: NSDecimalNumber.RoundingMode = .plain) -> Decimal {
        var source = self
        var result = Decimal()
        NSDecimalRound(&result, &source, scale, mode)
        return result
    }

    func roundedUSD(mode: NSDecimalNumber.RoundingMode = .plain) -> Decimal {
        rounded(scale: 2, mode: mode)
    }

    func roundedBTC(mode: NSDecimalNumber.RoundingMode = .down) -> Decimal {
        rounded(scale: 8, mode: mode)
    }
}

