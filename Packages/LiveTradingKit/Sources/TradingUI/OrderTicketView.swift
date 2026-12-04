import SwiftUI
import TradingLive

/// Offline simulated market order ticket supporting USD/BTC sizing and live-stream safety guards.
struct OrderTicketView: View {
    @Bindable var viewModel: TradingTerminalViewModel
    @FocusState private var isAmountFocused: Bool

    private let percentages: [(label: String, value: Decimal)] = [
        ("25%", Decimal(string: "0.25")!),
        ("50%", Decimal(string: "0.50")!),
        ("75%", Decimal(string: "0.75")!),
        (TradingStrings.orderPresetMax, 1)
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text(TradingStrings.orderTicketTitle)
                    .font(.headline)
                Spacer()
                Text(TradingStrings.orderTicketMarketBadge)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(TradingTheme.elevatedSurface)
                    .clipShape(Capsule())
            }

            if let staleMessage = viewModel.stalePriceBannerMessage {
                staleBanner(message: staleMessage)
            }

            sidePicker

            amountInputSection

            quickPercentageRow

            if let estimate = viewModel.estimatedOrderSummary {
                Text(estimate)
                    .font(.footnote.weight(.medium).monospacedDigit())
                    .foregroundStyle(.secondary)
            }

            if let warning = viewModel.validationWarning {
                Label(warning, systemImage: "exclamationmark.triangle.fill")
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(TradingTheme.bearish)
            }

            submitButton

            if let feedback = viewModel.orderFeedback {
                feedbackBanner(feedback)
            }
        }
        .tradingCard()
    }

    // MARK: - Subviews

    private func staleBanner(message: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "antenna.radiowaves.left.and.right.slash")
                .foregroundStyle(TradingTheme.warning)
            Text(message)
                .font(.caption)
                .foregroundStyle(.primary)
            Spacer(minLength: 4)
            Button(TradingStrings.actionRetry) {
                viewModel.reconnectStream()
            }
            .font(.caption.weight(.semibold))
        }
        .padding(10)
        .background(TradingTheme.warning.opacity(0.14))
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    private var sidePicker: some View {
        HStack(spacing: 8) {
            sideButton(title: TradingStrings.orderSideBuyButton, side: .buy, activeColor: TradingTheme.bullish)
            sideButton(title: TradingStrings.orderSideSellButton, side: .sell, activeColor: TradingTheme.bearish)
        }
    }

    private func sideButton(title: String, side: TradeSide, activeColor: Color) -> some View {
        let isSelected = viewModel.orderSide == side
        return Button {
            viewModel.orderSide = side
        } label: {
            Text(title)
                .font(.subheadline.weight(.bold))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
                .background(isSelected ? activeColor : TradingTheme.elevatedSurface)
                .foregroundStyle(isSelected ? Color.white : Color.primary)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    private var amountInputSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(TradingStrings.orderAmountLabel(unit: viewModel.inputMode.rawValue))
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)
                Spacer()
                Picker(TradingStrings.orderUnitLabel, selection: $viewModel.inputMode) {
                    ForEach(OrderInputMode.allCases, id: \.self) { mode in
                        Text(mode.rawValue).tag(mode)
                    }
                }
                .pickerStyle(.segmented)
                .frame(maxWidth: 130)
            }

            HStack(spacing: 8) {
                Text(viewModel.inputMode == .usd ? "$" : "₿")
                    .font(.headline.monospacedDigit())
                    .foregroundStyle(.secondary)

                TextField(
                    viewModel.inputMode == .usd ? "0.00" : "0.00000000",
                    text: $viewModel.amountText
                )
                .keyboardType(.decimalPad)
                .font(.title3.weight(.semibold).monospacedDigit())
                .focused($isAmountFocused)

                if !viewModel.amountText.isEmpty {
                    Button {
                        viewModel.amountText = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(TradingStrings.orderClearAmountAccessibility)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(TradingTheme.elevatedSurface)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
    }

    private var quickPercentageRow: some View {
        HStack(spacing: 8) {
            ForEach(percentages, id: \.label) { item in
                Button {
                    viewModel.selectPercentage(item.value)
                } label: {
                    Text(item.label)
                        .font(.caption.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 7)
                        .background(TradingTheme.elevatedSurface)
                        .foregroundStyle(.primary)
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var submitButton: some View {
        let tint = viewModel.orderSide == .buy ? TradingTheme.bullish : TradingTheme.bearish
        let priceLabel = viewModel.livePriceUSD.map { TradingFormatters.formatUSD($0) } ?? "--"
        let title = viewModel.orderSide == .buy
            ? TradingStrings.buyAtPrice(priceLabel)
            : TradingStrings.sellAtPrice(priceLabel)

        return Button {
            isAmountFocused = false
            Task { await viewModel.submitOrder() }
        } label: {
            HStack(spacing: 8) {
                if viewModel.isSubmittingOrder {
                    ProgressView()
                        .tint(.white)
                }
                Text(title)
                    .font(.headline.monospacedDigit())
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
            .background(viewModel.canSubmitOrder ? tint : tint.opacity(0.35))
            .foregroundStyle(Color.white)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(.plain)
        .disabled(!viewModel.canSubmitOrder)
        .sensoryFeedback(.success, trigger: viewModel.trades.count)
    }

    private func feedbackBanner(_ feedback: OrderFeedback) -> some View {
        let (icon, color, text): (String, Color, String) = switch feedback {
        case .success(let message):
            ("checkmark.circle.fill", TradingTheme.bullish, message)
        case .error(let message):
            ("xmark.octagon.fill", TradingTheme.bearish, message)
        }

        return HStack(spacing: 8) {
            Image(systemName: icon)
                .foregroundStyle(color)
            Text(text)
                .font(.caption.weight(.medium))
                .foregroundStyle(.primary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(color.opacity(0.12))
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
    }
}

#if DEBUG
#Preview("Buy Order (Live)") {
    OrderTicketView(viewModel: PreviewFixtures.makeViewModel())
        .padding()
}

#Preview("Sell Validation Warning (Dark)") {
    OrderTicketView(
        viewModel: PreviewFixtures.makeViewModel(
            connectionState: .connected,
            orderSide: .sell,
            inputMode: .btc,
            amountText: "1.5"
        )
    )
    .padding()
    .preferredColorScheme(.dark)
}

#Preview("Reconnecting Guard") {
    OrderTicketView(
        viewModel: PreviewFixtures.makeViewModel(
            connectionState: .reconnecting(attempt: 2),
            amountText: "500"
        )
    )
    .padding()
}
#endif

