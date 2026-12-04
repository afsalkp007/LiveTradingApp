import Foundation

/// Locale-consistent financial formatters ensuring BTCUSDT market data displays as USD.
public enum TradingFormatters {
    private static let usLocale = Locale(identifier: "en_US")
    private static let posixLocale = Locale(identifier: "en_US_POSIX")

    public static func formatUSD(_ value: Decimal, includeCode: Bool = false) -> String {
        let formatter = makeFormatter(
            locale: usLocale,
            numberStyle: .currency,
            minFractionDigits: 2,
            maxFractionDigits: 2,
            isUSD: true
        )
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
        let formatter = makeFormatter(
            locale: usLocale,
            numberStyle: .decimal,
            minFractionDigits: 4,
            maxFractionDigits: 8
        )
        let number = formatter.string(from: NSDecimalNumber(decimal: value)) ?? "0.0000"
        return "\(number) BTC"
    }

    public static func formatSignedPercent(_ value: Decimal) -> String {
        let formatter = makeFormatter(
            locale: usLocale,
            numberStyle: .decimal,
            minFractionDigits: 2,
            maxFractionDigits: 2
        )
        let absString = formatter.string(from: NSDecimalNumber(decimal: abs(value))) ?? "0.00"
        if value > 0 { return "+\(absString)%" }
        if value < 0 { return "-\(absString)%" }
        return "\(absString)%"
    }

    public static func formatCompactChartPrice(_ value: Decimal) -> String {
        let formatter = makeFormatter(
            locale: usLocale,
            numberStyle: .currency,
            minFractionDigits: 0,
            maxFractionDigits: 0,
            isUSD: true
        )
        return formatter.string(from: NSDecimalNumber(decimal: value)) ?? "$0"
    }

    public static func formatInputNumber(_ value: Decimal, maxFractionDigits: Int) -> String {
        let formatter = makeFormatter(
            locale: posixLocale,
            numberStyle: .decimal,
            minFractionDigits: 0,
            maxFractionDigits: maxFractionDigits,
            usesGroupingSeparator: false
        )
        return formatter.string(from: NSDecimalNumber(decimal: value)) ?? "0"
    }

    private static func makeFormatter(
        locale: Locale,
        numberStyle: NumberFormatter.Style,
        minFractionDigits: Int,
        maxFractionDigits: Int,
        isUSD: Bool = false,
        usesGroupingSeparator: Bool = true
    ) -> NumberFormatter {
        let formatter = NumberFormatter()
        formatter.locale = locale
        formatter.numberStyle = numberStyle
        formatter.usesGroupingSeparator = usesGroupingSeparator
        formatter.minimumFractionDigits = minFractionDigits
        formatter.maximumFractionDigits = maxFractionDigits
        if isUSD {
            formatter.currencyCode = "USD"
            formatter.currencySymbol = "$"
        }
        return formatter
    }
}

