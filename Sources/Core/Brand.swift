// SPDX-License-Identifier: GPL-3.0-only
import SwiftUI
import UIKit

/// Minimal localization helper — mirrors Facet's `L()` signature.
func L(_ key: String) -> String { NSLocalizedString(key, comment: "") }

/// CardMuse brand + design tokens, adaptive to light and dark.
/// Light values come from the cardmuse.app source (dist/assets/*.css):
/// `--brand-red`, `--cm-accent-hover`, `--cm-accent-soft`, `--ink`, `--paper`,
/// `--muted`, `--line`. Dark values are tuned to match on a warm near-black.
/// The site's `--sans` stack is `Inter, -apple-system, …`; we don't ship a font
/// file, so iOS resolves it to the system font (SF) — the site's own fallback.
enum CardMuseBrand {
    static let name = "CardMuse"

    /// A colour that follows the system appearance.
    private static func dynamic(_ light: UInt32, _ dark: UInt32) -> Color {
        Color(uiColor: UIColor { traits in
            UIColor(hex: traits.userInterfaceStyle == .dark ? dark : light)
        })
    }

    static let accent = dynamic(0xFF3B12, 0xFF5A33)       // --brand-red
    static let accentHover = dynamic(0xB92E12, 0xD83A1C)  // primary button fill
    static let accentSoft = dynamic(0xFFF0EB, 0x3A211A)   // tinted surface
    static let ink = dynamic(0x111115, 0xF3F2ED)          // primary text
    static let paper = dynamic(0xF5F4EF, 0x0E0E11)        // screen background
    static let surface = dynamic(0xFFFFFF, 0x1C1C21)      // cards / grouped surfaces
    static let surfaceMuted = dynamic(0xEFEEE8, 0x26262C) // secondary button fill
    static let muted = dynamic(0x5B655F, 0x9AA09A)        // secondary text
    static let line = dynamic(0xDCE1D8, 0x33333B)         // hairlines / borders
    static let onAccent = Color.white
    static let positive = dynamic(0x1E8E4E, 0x37C172)     // success check
    static let positiveSoft = dynamic(0xEAF6EE, 0x18311F) // success surface

    static let radius: CGFloat = 12

    static let helpURL = URL(string: "https://cardmuse.app/help.html")!
    static let supportEmail = "support@cardmuse.app"
}

extension Color {
    init(hex: UInt32) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: 1
        )
    }
}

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
