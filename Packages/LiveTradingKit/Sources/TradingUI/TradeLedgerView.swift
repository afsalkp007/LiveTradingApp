import SwiftUI
import TradingLive

/// Chronological on-device ledger of simulated market orders.
struct TradeLedgerView: View {
    let trades: [ExecutedTrade]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(TradingStrings.ledgerTitle)
                    .font(.headline)
                Spacer()
                Text("\(trades.count)")
                    .font(.caption.weight(.semibold).monospacedDigit())
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(TradingTheme.elevatedSurface)
                    .clipShape(Capsule())
            }

            if trades.isEmpty {
                emptyState
            } else {
                LazyVStack(spacing: 10) {
                    ForEach(trades) { trade in
                        TradeRowView(trade: trade)
                    }
                }
            }
        }
        .tradingCard()
    }

    private var emptyState: some View {
        VStack(spacing: 8) {
            Image(systemName: "list.bullet.rectangle.portrait")
                .font(.title2)
                .foregroundStyle(.secondary)
            Text(TradingStrings.ledgerEmptyTitle)
                .font(.subheadline.weight(.semibold))
            Text(TradingStrings.ledgerEmptySubtitle)
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 20)
    }
}

private struct TradeRowView: View {
    let trade: ExecutedTrade

    @Environment(\.locale) private var locale
    @Environment(\.calendar) private var calendar
    @Environment(\.timeZone) private var timeZone

    private var sideColor: Color {
        trade.side == .buy ? TradingTheme.bullish : TradingTheme.bearish
    }

    private var sideLabel: String {
        trade.side == .buy ? TradingStrings.ledgerSideBuy : TradingStrings.ledgerSideSell
    }

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) {
                sideBadge
                detailsColumn
                Spacer(minLength: 8)
                amountsColumn(alignment: .trailing)
            }
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    sideBadge
                    Spacer()
                    Text(
                        trade.executedAt,
                        format: Date.FormatStyle(
                            locale: locale,
                            calendar: calendar,
                            timeZone: timeZone
                        )
                        .month()
                        .day()
                        .hour()
                        .minute()
                        .second()
                    )
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
                detailsColumn
                amountsColumn(alignment: .leading)
            }
        }
        .padding(12)
        .background(TradingTheme.elevatedSurface)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private var sideBadge: some View {
        Text(sideLabel)
            .font(.caption2.weight(.bold))
            .foregroundStyle(sideColor)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(sideColor.opacity(0.14))
            .clipShape(Capsule())
    }

    private var detailsColumn: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(TradingFormatters.formatBTC(trade.btcQuantity))
                .font(.subheadline.weight(.semibold).monospacedDigit())
            Text(TradingStrings.ledgerAtPrice(TradingFormatters.formatUSD(trade.executionPriceUSD, includeCode: true)))
                .font(.caption.monospacedDigit())
                .foregroundStyle(.secondary)
        }
    }

    private func amountsColumn(alignment: HorizontalAlignment) -> some View {
        VStack(alignment: alignment, spacing: 2) {
            Text(TradingFormatters.formatUSD(trade.usdTotal, includeCode: true))
                .font(.subheadline.weight(.bold).monospacedDigit())
            Text(
                trade.executedAt,
                format: Date.FormatStyle(
                    locale: locale,
                    calendar: calendar,
                    timeZone: timeZone
                )
                .hour()
                .minute()
                .second()
            )
                .font(.caption2.monospacedDigit())
                .foregroundStyle(.secondary)
        }
    }
}

#if DEBUG
#Preview("Populated") {
    TradeLedgerView(trades: PreviewFixtures.trades)
        .padding()
}

#Preview("Empty (Dark)") {
    TradeLedgerView(trades: [])
        .padding()
        .preferredColorScheme(.dark)
}
#endif

