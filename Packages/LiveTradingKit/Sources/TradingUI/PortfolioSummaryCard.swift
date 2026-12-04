import SwiftUI
import TradingLive

/// Displays dynamic total portfolio value, P&L, and dual USD / BTC wallet balances.
struct PortfolioSummaryCard: View {
    let summary: PortfolioSummary

    private var pnlColor: Color {
        if summary.netPnLUSD > 0 { return TradingTheme.bullish }
        if summary.netPnLUSD < 0 { return TradingTheme.bearish }
        return .secondary
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline) {
                    totalValueBlock
                    Spacer(minLength: 12)
                    pnlBadge
                }
                VStack(alignment: .leading, spacing: 8) {
                    totalValueBlock
                    pnlBadge
                }
            }

            Divider()

            ViewThatFits(in: .horizontal) {
                HStack(spacing: 12) {
                    walletTile(
                        title: TradingStrings.walletUSDTitle,
                        value: TradingFormatters.formatUSD(summary.usdBalance, includeCode: true),
                        subtitle: TradingStrings.walletUSDSubtitle,
                        systemImage: "dollarsign.circle.fill",
                        tint: TradingTheme.accent
                    )
                    walletTile(
                        title: TradingStrings.walletBTCTitle,
                        value: TradingFormatters.formatBTC(summary.btcBalance),
                        subtitle: TradingStrings.walletBTCApproxValuation(TradingFormatters.formatUSD(summary.btcValuationUSD)),
                        systemImage: "bitcoinsign.circle.fill",
                        tint: TradingTheme.warning
                    )
                }
                VStack(spacing: 10) {
                    walletTile(
                        title: TradingStrings.walletUSDTitle,
                        value: TradingFormatters.formatUSD(summary.usdBalance, includeCode: true),
                        subtitle: TradingStrings.walletUSDSubtitle,
                        systemImage: "dollarsign.circle.fill",
                        tint: TradingTheme.accent
                    )
                    walletTile(
                        title: TradingStrings.walletBTCTitle,
                        value: TradingFormatters.formatBTC(summary.btcBalance),
                        subtitle: TradingStrings.walletBTCApproxValuation(TradingFormatters.formatUSD(summary.btcValuationUSD)),
                        systemImage: "bitcoinsign.circle.fill",
                        tint: TradingTheme.warning
                    )
                }
            }
        }
        .tradingCard()
    }

    private var totalValueBlock: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(TradingStrings.portfolioTotalValueTitle)
                .font(.caption.weight(.medium))
                .foregroundStyle(.secondary)
            Text(TradingFormatters.formatUSD(summary.totalValueUSD, includeCode: true))
                .font(.title2.weight(.bold).monospacedDigit())
                .foregroundStyle(.primary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
    }

    private var pnlBadge: some View {
        let pnlText = "\(TradingFormatters.formatSignedUSD(summary.netPnLUSD)) (\(TradingFormatters.formatSignedPercent(summary.netPnLPercent)))"
        return Text(pnlText)
            .font(.caption.weight(.semibold).monospacedDigit())
            .foregroundStyle(pnlColor)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(pnlColor.opacity(0.12))
            .clipShape(Capsule())
    }

    private func walletTile(
        title: String,
        value: String,
        subtitle: String,
        systemImage: String,
        tint: Color
    ) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                Image(systemName: systemImage)
                    .foregroundStyle(tint)
                Text(title)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
            }
            Text(value)
                .font(.subheadline.weight(.bold).monospacedDigit())
                .foregroundStyle(.primary)
            Text(subtitle)
                .font(.caption2.monospacedDigit())
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(TradingTheme.elevatedSurface)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

#if DEBUG
#Preview("Profit (Light)") {
    PortfolioSummaryCard(summary: PreviewFixtures.portfolioSummary)
        .padding()
}

#Preview("Loss (Dark)") {
    PortfolioSummaryCard(summary: PreviewFixtures.lossPortfolioSummary)
        .padding()
        .preferredColorScheme(.dark)
}
#endif

