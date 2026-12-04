import Charts
import SwiftUI
import TradingLive

/// Interactive K-Line candlestick chart built with Swift Charts.
struct CandlestickChartView: View {
    let candles: [Candle]
    let livePriceUSD: Decimal?
    let selectedTimeframe: Timeframe
    let isLoading: Bool
    let errorMessage: String?
    let chartHeight: CGFloat
    let onSelectTimeframe: (Timeframe) -> Void
    let onRetry: () -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.locale) private var locale
    @Environment(\.calendar) private var calendar
    @Environment(\.timeZone) private var timeZone
    @State private var selectedDate: Date?

    private var visibleCandles: [Candle] {
        Array(candles.suffix(42))
    }

    private var inspectedCandle: Candle? {
        guard let selectedDate else { return nil }
        return visibleCandles.min {
            abs($0.openTime.timeIntervalSince(selectedDate)) < abs($1.openTime.timeIntervalSince(selectedDate))
        }
    }

    private var yBounds: (min: Double, max: Double) {
        let lows = visibleCandles.map { NSDecimalNumber(decimal: $0.low).doubleValue }
        let highs = visibleCandles.map { NSDecimalNumber(decimal: $0.high).doubleValue }
        guard let minLow = lows.min(), let maxHigh = highs.max() else {
            return (0, 100)
        }
        let span = max(maxHigh - minLow, maxHigh * 0.002)
        return (minLow - span * 0.12, maxHigh + span * 0.12)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            timeframeBar

            if let errorMessage, !visibleCandles.isEmpty {
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(TradingTheme.warning)
                    Text(errorMessage)
                        .font(.caption)
                        .foregroundStyle(.primary)
                    Spacer(minLength: 4)
                    Button(TradingStrings.actionRetry, action: onRetry)
                        .font(.caption.weight(.semibold))
                }
                .padding(10)
                .background(TradingTheme.warning.opacity(0.14))
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            }

            if let inspectedCandle {
                ohlcInspector(for: inspectedCandle)
            }

            chartBody
                .frame(height: chartHeight)
        }
        .tradingCard()
    }

    // MARK: - Subviews

    private var timeframeBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(Timeframe.allCases) { timeframe in
                    let isSelected = timeframe == selectedTimeframe
                    Button {
                        onSelectTimeframe(timeframe)
                    } label: {
                        Text(timeframe.displayTitle)
                            .font(.caption.weight(.semibold))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(isSelected ? TradingTheme.accent : TradingTheme.elevatedSurface)
                            .foregroundStyle(isSelected ? Color.white : Color.primary)
                            .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(TradingStrings.chartTimeframeAccessibility(timeframe.displayTitle))
                }
            }
        }
    }

    @ViewBuilder
    private var chartBody: some View {
        if let errorMessage, visibleCandles.isEmpty {
            VStack(spacing: 12) {
                Image(systemName: "wifi.exclamationmark")
                    .font(.title2)
                    .foregroundStyle(TradingTheme.warning)
                Text(errorMessage)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                Button(TradingStrings.actionRetry) {
                    onRetry()
                }
                .buttonStyle(.borderedProminent)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if isLoading && visibleCandles.isEmpty {
            VStack(spacing: 10) {
                ProgressView()
                Text(TradingStrings.chartLoading)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if visibleCandles.isEmpty {
            Text(TradingStrings.chartEmpty)
                .font(.footnote)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            candlestickChart
        }
    }

    private var candlestickChart: some View {
        let bounds = yBounds
        let dojiThickness = max((bounds.max - bounds.min) * 0.008, 0.5)
        let xLabelCount = dynamicTypeSize.isAccessibilitySize ? 2 : 4
        let yLabelCount = dynamicTypeSize.isAccessibilitySize ? 3 : 4

        return Chart {
            ForEach(visibleCandles) { candle in
                let isBullish = candle.close >= candle.open
                let color = isBullish ? TradingTheme.bullish : TradingTheme.bearish
                let low = NSDecimalNumber(decimal: candle.low).doubleValue
                let high = NSDecimalNumber(decimal: candle.high).doubleValue
                let open = NSDecimalNumber(decimal: candle.open).doubleValue
                let close = NSDecimalNumber(decimal: candle.close).doubleValue
                let bodyLow = min(open, close)
                let bodyHigh = max(max(open, close), bodyLow + dojiThickness)

                RuleMark(
                    x: .value("Time", candle.openTime),
                    yStart: .value("Low", low),
                    yEnd: .value("High", high)
                )
                .foregroundStyle(color)
                .lineStyle(StrokeStyle(lineWidth: 1.5))

                RectangleMark(
                    x: .value("Time", candle.openTime),
                    yStart: .value("Open", bodyLow),
                    yEnd: .value("Close", bodyHigh),
                    width: .fixed(6)
                )
                .foregroundStyle(color)
                .cornerRadius(1.5)
            }

            if let livePriceUSD {
                let priceValue = NSDecimalNumber(decimal: livePriceUSD).doubleValue
                RuleMark(y: .value("Live Price", priceValue))
                    .foregroundStyle(TradingTheme.accent.opacity(0.7))
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 4]))
            }

            if let inspectedCandle {
                RuleMark(x: .value("Selected", inspectedCandle.openTime))
                    .foregroundStyle(.secondary.opacity(0.45))
                    .lineStyle(StrokeStyle(lineWidth: 1))
            }
        }
        .chartYScale(domain: bounds.min...bounds.max)
        .chartXSelection(value: $selectedDate)
        .chartYAxis {
            AxisMarks(position: .trailing, values: .automatic(desiredCount: yLabelCount)) { value in
                AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5))
                    .foregroundStyle(TradingTheme.border)
                AxisValueLabel {
                    if let doubleVal = value.as(Double.self) {
                        Text(TradingFormatters.formatCompactChartPrice(Decimal(doubleVal)))
                            .font(.caption2.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
        .chartXAxis {
            AxisMarks(values: .automatic(desiredCount: xLabelCount)) { _ in
                AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5))
                    .foregroundStyle(TradingTheme.border.opacity(0.5))
                AxisValueLabel(
                    format: Date.FormatStyle(
                        locale: locale,
                        calendar: calendar,
                        timeZone: timeZone
                    )
                    .hour()
                    .minute()
                )
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func ohlcInspector(for candle: Candle) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) {
                ohlcCell(TradingStrings.ohlcOpenLabel, candle.open)
                ohlcCell(TradingStrings.ohlcHighLabel, candle.high)
                ohlcCell(TradingStrings.ohlcLowLabel, candle.low)
                ohlcCell(TradingStrings.ohlcCloseLabel, candle.close)
            }
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 12) {
                    ohlcCell(TradingStrings.ohlcOpenLabel, candle.open)
                    ohlcCell(TradingStrings.ohlcHighLabel, candle.high)
                }
                HStack(spacing: 12) {
                    ohlcCell(TradingStrings.ohlcLowLabel, candle.low)
                    ohlcCell(TradingStrings.ohlcCloseLabel, candle.close)
                }
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(TradingTheme.elevatedSurface)
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
    }

    private func ohlcCell(_ label: String, _ value: Decimal) -> some View {
        HStack(spacing: 4) {
            Text(label)
                .font(.caption2.weight(.bold))
                .foregroundStyle(.secondary)
            Text(TradingFormatters.formatUSD(value))
                .font(.caption2.monospacedDigit())
        }
    }
}

#if DEBUG
#Preview("Populated") {
    CandlestickChartView(
        candles: PreviewFixtures.candles,
        livePriceUSD: PreviewFixtures.livePriceUSD,
        selectedTimeframe: .oneMinute,
        isLoading: false,
        errorMessage: nil,
        chartHeight: 240,
        onSelectTimeframe: { _ in },
        onRetry: {}
    )
    .padding()
}

#Preview("Offline Error (Dark)") {
    CandlestickChartView(
        candles: [],
        livePriceUSD: nil,
        selectedTimeframe: .oneHour,
        isLoading: false,
        errorMessage: TradingStrings.historyConnectivityError,
        chartHeight: 240,
        onSelectTimeframe: { _ in },
        onRetry: {}
    )
    .padding()
    .preferredColorScheme(.dark)
}
#endif

