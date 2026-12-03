import SwiftUI
import UIKit

extension UIColor {
    convenience init(hex: UInt32) {
        self.init(
            red: CGFloat((hex >> 16) & 0xFF) / 255,
            green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255,
            alpha: 1
        )
    }
}

extension Color {
    /// Colore che cambia da solo tra tema chiaro e scuro.
    init(light: UInt32, dark: UInt32) {
        self.init(uiColor: UIColor { traits in
            traits.userInterfaceStyle == .dark ? UIColor(hex: dark) : UIColor(hex: light)
        })
    }
}

/// La stessa palette verde menta dell'app Android.
enum Palette {
    static let primary = Color(light: 0x1B8A6B, dark: 0x8AD5B6)
    static let primaryContainer = Color(light: 0xB5F1D8, dark: 0x005139)
    static let onPrimaryContainer = Color(light: 0x002117, dark: 0xA6F2D1)
    static let secondaryContainer = Color(light: 0xCEE9DA, dark: 0x354B40)
    static let background = Color(light: 0xF6FBF7, dark: 0x0F1512)
    static let card = Color(light: 0xFFFFFF, dark: 0x1B211E)
    static let field = Color(light: 0xEAEFEB, dark: 0x252B28)
    static let outline = Color(light: 0x707973, dark: 0x8A938C)
    static let outlineVariant = Color(light: 0xBFC9C2, dark: 0x404944)
    static let toastBackground = Color(light: 0x2C322E, dark: 0xDFE4DF)
    static let toastText = Color(light: 0xFFFFFF, dark: 0x171D1A)
    static let toastAction = Color(light: 0x8AD5B6, dark: 0x1B8A6B)

    /// Quanto manca alla scadenza.
    static func urgency(_ daysLeft: Int) -> Color {
        switch daysLeft {
        case ..<0: return Color(light: 0xBA1A1A, dark: 0xFFB4AB)
        case 0...1: return Color(light: 0xD9480F, dark: 0xFFB68A)
        case 2...3: return Color(light: 0xB07700, dark: 0xF5C451)
        case 4...7: return Color(light: 0x1C6BB0, dark: 0x9CCBFF)
        default: return Color(light: 0x1B8A6B, dark: 0x8AD5B6)
        }
    }
}

enum ThemeApplier {
    /// Applica il tema a tutte le finestre (anche fogli e avvisi).
    static func apply(_ mode: ThemeMode) {
        let style: UIUserInterfaceStyle
        switch mode {
        case .system: style = .unspecified
        case .light: style = .light
        case .dark: style = .dark
        }
        for scene in UIApplication.shared.connectedScenes {
            guard let windowScene = scene as? UIWindowScene else { continue }
            for window in windowScene.windows { window.overrideUserInterfaceStyle = style }
        }
    }
}
