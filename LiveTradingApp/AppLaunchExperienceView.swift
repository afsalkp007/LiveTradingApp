import SwiftUI
import TradingUI

/// Brief branded handoff from the static system launch screen to the live terminal.
/// The terminal starts loading behind the overlay, so the transition never delays market data.
struct AppLaunchExperienceView: View {
    let terminal: TradingTerminalView

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isPresented = true

    var body: some View {
        ZStack {
            terminal

            if isPresented {
                launchOverlay
                    .transition(.opacity)
                    .zIndex(1)
            }
        }
        .task {
            try? await Task.sleep(for: .milliseconds(450))
            guard !Task.isCancelled else { return }

            if reduceMotion {
                isPresented = false
            } else {
                withAnimation(.easeOut(duration: 0.25)) {
                    isPresented = false
                }
            }
        }
    }

    private var launchOverlay: some View {
        GeometryReader { geometry in
            ZStack {
                Color("LaunchBackground")
                    .ignoresSafeArea()

                Circle()
                    .fill(TradingTheme.accent.opacity(0.12))
                    .frame(width: 320, height: 320)
                    .blur(radius: 40)
                    .offset(
                        x: geometry.size.width * 0.32,
                        y: -geometry.size.height * 0.34
                    )

                VStack(spacing: 14) {
                    Image("LaunchLogo")
                        .resizable()
                        .interpolation(.high)
                        .frame(width: 120, height: 120)
                        .shadow(color: .black.opacity(0.18), radius: 18, y: 8)

                    VStack(spacing: 5) {
                        Text("BTC Paper Trader")
                            .font(.title3.weight(.bold))
                            .foregroundStyle(.primary)
                        Text("Live market data. Local paper trades.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }

                    HStack(spacing: 6) {
                        Circle()
                            .fill(TradingTheme.bullish)
                            .frame(width: 7, height: 7)
                        Text("Paper trading simulator")
                            .font(.caption.weight(.medium))
                            .foregroundStyle(.secondary)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(TradingTheme.surface.opacity(0.82))
                    .clipShape(Capsule())
                    .overlay {
                        Capsule()
                            .strokeBorder(TradingTheme.border, lineWidth: 1)
                    }
                }
                .padding(.horizontal, 24)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .accessibilityElement(children: .combine)
                .accessibilityLabel("BTC Paper Trader, loading paper trading terminal")
            }
        }
    }
}

#if DEBUG
#Preview("Launch Experience (Dark)") {
    AppLaunchExperienceView(terminal: AppComposer.makeRootView(inMemory: true))
        .preferredColorScheme(.dark)
}
#endif
