import Foundation
import TradingDomain

/// Locale-consistent financial formatters ensuring BTCUSDT market data displays as USD.
public enum TradingFormatters {
    private static let usLocale = Locale(identifier: "en_US")
    private static let posixLocale = Locale(identifier: "en_US_POSIX")

    public static func formatUSD(_ value: Decimal, includeCode: Bool = false) -> String {
        let formatter = NumberFormatter()
        formatter.locale = usLocale
        formatter.numberStyle = .currency
        formatter.currencyCode = "USD"
        formatter.currencySymbol = "$"
        formatter.minimumFractionDigits = 2
        formatter.maximumFractionDigits = 2
        let base = formatter.string(from: NSDecimalNumber(decimal: value)) ?? "$0.00"
        return includeCode ? "\(base) USD" : base
    }

    public static func formatSignedUSD(_ value: Decimal) -> String {
        if value > 0 {
            return "+\(formatUSD(value))"
        } else if value < 0 {
            return "-\(formatUSD(abs(value)))"
        }
        return formatUSD(0)
    }

    public static func formatBTC(_ value: Decimal) -> String {
        let formatter = NumberFormatter()
        formatter.locale = usLocale
        formatter.numberStyle = .decimal
        formatter.minimumFractionDigits = 4
        formatter.maximumFractionDigits = 8
        let number = formatter.string(from: NSDecimalNumber(decimal: value)) ?? "0.0000"
        return "\(number) BTC"
    }

    public static func formatSignedPercent(_ value: Decimal) -> String {
        let formatter = NumberFormatter()
        formatter.locale = usLocale
        formatter.numberStyle = .decimal
        formatter.minimumFractionDigits = 2
        formatter.maximumFractionDigits = 2
        let absString = formatter.string(from: NSDecimalNumber(decimal: abs(value))) ?? "0.00"
        if value > 0 { return "+\(absString)%" }
        if value < 0 { return "-\(absString)%" }
        return "\(absString)%"
    }

    public static func formatCompactChartPrice(_ value: Decimal) -> String {
        let formatter = NumberFormatter()
        formatter.locale = usLocale
        formatter.numberStyle = .currency
        formatter.currencyCode = "USD"
        formatter.currencySymbol = "$"
        formatter.minimumFractionDigits = 0
        formatter.maximumFractionDigits = 0
        return formatter.string(from: NSDecimalNumber(decimal: value)) ?? "$0"
    }

    public static func formatInputNumber(_ value: Decimal, maxFractionDigits: Int) -> String {
        let formatter = NumberFormatter()
        formatter.locale = posixLocale
        formatter.numberStyle = .decimal
        formatter.usesGroupingSeparator = false
        formatter.minimumFractionDigits = 0
        formatter.maximumFractionDigits = maxFractionDigits
        return formatter.string(from: NSDecimalNumber(decimal: value)) ?? "0"
    }
}

