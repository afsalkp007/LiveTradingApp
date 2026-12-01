import SwiftUI
import UIKit

/// Semantic color tokens and card styling supporting Light/Dark mode and high-contrast legibility.
public enum TradingTheme {
    public static let background = adaptiveColor(
        light: UIColor(red: 0.96, green: 0.97, blue: 0.98, alpha: 1),
        dark: UIColor(red: 0.05, green: 0.07, blue: 0.11, alpha: 1)
    )

    public static let surface = adaptiveColor(
        light: UIColor.white,
        dark: UIColor(red: 0.09, green: 0.12, blue: 0.18, alpha: 1)
    )

    public static let elevatedSurface = adaptiveColor(
        light: UIColor(red: 0.93, green: 0.95, blue: 0.97, alpha: 1),
        dark: UIColor(red: 0.13, green: 0.17, blue: 0.25, alpha: 1)
    )

    public static let border = adaptiveColor(
        light: UIColor(red: 0.86, green: 0.89, blue: 0.93, alpha: 1),
        dark: UIColor(red: 0.19, green: 0.25, blue: 0.34, alpha: 1)
    )

    public static let bullish = adaptiveColor(
        light: UIColor(red: 0.04, green: 0.62, blue: 0.42, alpha: 1),
        dark: UIColor(red: 0.12, green: 0.80, blue: 0.54, alpha: 1)
    )

    public static let bearish = adaptiveColor(
        light: UIColor(red: 0.82, green: 0.18, blue: 0.24, alpha: 1),
        dark: UIColor(red: 0.96, green: 0.32, blue: 0.37, alpha: 1)
    )

    public static let warning = adaptiveColor(
        light: UIColor(red: 0.78, green: 0.46, blue: 0.02, alpha: 1),
        dark: UIColor(red: 0.98, green: 0.70, blue: 0.20, alpha: 1)
    )

    public static let accent = adaptiveColor(
        light: UIColor(red: 0.11, green: 0.39, blue: 0.88, alpha: 1),
        dark: UIColor(red: 0.32, green: 0.60, blue: 0.98, alpha: 1)
    )

    private static func adaptiveColor(light: UIColor, dark: UIColor) -> Color {
        Color(uiColor: UIColor { traitCollection in
            traitCollection.userInterfaceStyle == .dark ? dark : light
        })
    }
}

struct TradingCardModifier: ViewModifier {
    func body(content: Content) -> some View {
        content
            .padding(16)
            .background(TradingTheme.surface)
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(TradingTheme.border, lineWidth: 1)
            )
    }
}

extension View {
    func tradingCard() -> some View {
        modifier(TradingCardModifier())
    }
}

