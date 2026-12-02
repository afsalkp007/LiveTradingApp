import SwiftUI
import TradingDomain
import TradingPresentation

/// Root trading simulator interface adapting across Portrait, Landscape, and iPhone Duo viewports.
public struct TradingTerminalView: View {
    @Environment(\.scenePhase) private var scenePhase
    @State private var viewModel: TradingTerminalViewModel
    @State private var isResetConfirmationPresented = false

    public init(viewModel: TradingTerminalViewModel) {
        self._viewModel = State(initialValue: viewModel)
    }

    public var body: some View {
        GeometryReader { geometry in
            let isSplitLayout = geometry.size.width >= 640

            NavigationStack {
                Group {
                    if isSplitLayout {
                        splitTerminalLayout(totalHeight: geometry.size.height)
                    } else {
                        compactTerminalLayout
                    }
                }
                .background(TradingTheme.background.ignoresSafeArea())
                .navigationTitle(TradingStrings.terminalNavigationTitle)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        Menu {
                            Button(role: .destructive) {
                                isResetConfirmationPresented = true
                            } label: {
                                Label(TradingStrings.actionResetAccount, systemImage: "arrow.counterclockwise")
                            }
                            .disabled(viewModel.persistenceErrorMessage != nil)
                            Button {
                                Task { await viewModel.retryHistory() }
                            } label: {
                                Label(TradingStrings.actionRefreshMarket, systemImage: "arrow.clockwise")
                            }
                        } label: {
                            Image(systemName: "ellipsis")
                                .accessibilityLabel(TradingStrings.accountActionsAccessibility)
                        }
                    }
                }
            }
        }
        .task {
            await viewModel.startIfNeeded()
        }
        .onChange(of: scenePhase) { _, newPhase in
            switch newPhase {
            case .active:
                viewModel.handleDidBecomeActive()
            case .background:
                viewModel.stopStream()
            case .inactive:
                break
            @unknown default:
                break
            }
        }
        .confirmationDialog(
            TradingStrings.resetDialogTitle,
            isPresented: $isResetConfirmationPresented,
            titleVisibility: .visible
        ) {
            Button(TradingStrings.resetDialogConfirm, role: .destructive) {
                Task { await viewModel.resetAccount() }
            }
            Button(TradingStrings.resetDialogCancel, role: .cancel) {}
        } message: {
            Text(TradingStrings.resetDialogMessage)
        }
    }

    // MARK: - Adaptive Layouts

    private var compactTerminalLayout: some View {
        ScrollView {
            VStack(spacing: 14) {
                persistenceBanner
                marketTickerHeader

                CandlestickChartView(
                    candles: viewModel.candles,
                    livePriceUSD: viewModel.livePriceUSD,
                    selectedTimeframe: viewModel.selectedTimeframe,
                    isLoading: viewModel.isLoadingHistory,
                    errorMessage: viewModel.historyErrorMessage,
                    chartHeight: 240,
                    onSelectTimeframe: { timeframe in
                        Task { await viewModel.selectTimeframe(timeframe) }
                    },
                    onRetry: {
                        Task { await viewModel.retryHistory() }
                    }
                )

                PortfolioSummaryCard(summary: viewModel.portfolio)

                OrderTicketView(viewModel: viewModel)

                TradeLedgerView(trades: viewModel.trades)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
        }
        .scrollDismissesKeyboard(.interactively)
    }

    /// Two-pane layout optimized for iPhone Duo unfolded and iPhone Landscape.
    private func splitTerminalLayout(totalHeight: CGFloat) -> some View {
        let chartHeight = max(180, min(320, totalHeight * 0.42))

        return HStack(alignment: .top, spacing: 16) {
            ScrollView {
                VStack(spacing: 14) {
                    persistenceBanner
                    marketTickerHeader

                    CandlestickChartView(
                        candles: viewModel.candles,
                        livePriceUSD: viewModel.livePriceUSD,
                        selectedTimeframe: viewModel.selectedTimeframe,
                        isLoading: viewModel.isLoadingHistory,
                        errorMessage: viewModel.historyErrorMessage,
                        chartHeight: chartHeight,
                        onSelectTimeframe: { timeframe in
                            Task { await viewModel.selectTimeframe(timeframe) }
                        },
                        onRetry: {
                            Task { await viewModel.retryHistory() }
                        }
                    )

                    PortfolioSummaryCard(summary: viewModel.portfolio)
                }
                .padding(.vertical, 12)
            }
            .frame(maxWidth: .infinity)

            ScrollView {
                VStack(spacing: 14) {
                    OrderTicketView(viewModel: viewModel)
                    TradeLedgerView(trades: viewModel.trades)
                }
                .padding(.vertical, 12)
            }
            .frame(maxWidth: .infinity)
        }
        .padding(.horizontal, 16)
        .scrollDismissesKeyboard(.interactively)
    }

    // MARK: - Header & Status

    @ViewBuilder
    private var persistenceBanner: some View {
        if let message = viewModel.persistenceErrorMessage {
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: "externaldrive.badge.exclamationmark")
                    .foregroundStyle(TradingTheme.bearish)
                Text(message)
                    .font(.caption)
                    .foregroundStyle(.primary)
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(TradingTheme.bearish.opacity(0.12))
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
    }

    private var marketTickerHeader: some View {
        VStack(alignment: .leading, spacing: 10) {
            ViewThatFits(in: .horizontal) {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(alignment: .center) {
                        Text(TradingStrings.marketPairSubtitle)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                        Spacer(minLength: 8)
                        connectionPill
                    }
                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                        priceText
                        Spacer(minLength: 8)
                        if let change = viewModel.sessionChangePercent {
                            changeBadge(change)
                        }
                    }
                }
                VStack(alignment: .leading, spacing: 8) {
                    connectionPill
                    Text(TradingStrings.marketPairSubtitle)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                    priceText
                    if let change = viewModel.sessionChangePercent {
                        changeBadge(change)
                    }
                }
            }

            if let staleMessage = viewModel.stalePriceBannerMessage {
                HStack(spacing: 8) {
                    Image(systemName: "antenna.radiowaves.left.and.right.slash")
                        .foregroundStyle(TradingTheme.warning)
                    Text(staleMessage)
                        .font(.caption)
                        .foregroundStyle(.primary)
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(TradingTheme.warning.opacity(0.14))
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .tradingCard()
    }

    private var priceText: some View {
        Text(viewModel.livePriceUSD.map { TradingFormatters.formatUSD($0, includeCode: true) } ?? "--")
            .font(.title.weight(.bold).monospacedDigit())
            .foregroundStyle(priceTint)
            .lineLimit(1)
            .minimumScaleFactor(0.65)
            .contentTransition(.numericText())
    }

    private var priceTint: Color {
        switch viewModel.priceDirection {
        case .up: return TradingTheme.bullish
        case .down: return TradingTheme.bearish
        case .neutral: return .primary
        }
    }

    private func changeBadge(_ change: Decimal) -> some View {
        let color = change >= 0 ? TradingTheme.bullish : TradingTheme.bearish
        return Text(TradingFormatters.formatSignedPercent(change))
            .font(.subheadline.weight(.bold).monospacedDigit())
            .foregroundStyle(color)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(color.opacity(0.12))
            .clipShape(Capsule())
    }

    private var connectionPill: some View {
        let (label, color): (String, Color) = switch viewModel.connectionState {
        case .connected:
            (TradingStrings.streamStatusLive, TradingTheme.bullish)
        case .connecting:
            (TradingStrings.streamStatusConnecting, TradingTheme.accent)
        case .reconnecting:
            (TradingStrings.streamStatusReconnecting, TradingTheme.warning)
        case .disconnected, .failed:
            (TradingStrings.streamStatusOffline, TradingTheme.bearish)
        }

        return HStack(spacing: 6) {
            Circle()
                .fill(color)
                .frame(width: 8, height: 8)
            Text(label)
                .font(.caption.weight(.semibold))
                .foregroundStyle(color)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 4)
        .background(color.opacity(0.12))
        .clipShape(Capsule())
    }
}

