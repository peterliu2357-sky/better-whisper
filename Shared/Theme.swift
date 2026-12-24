import CoreText
import SwiftUI
import UIKit

/// The "Studio" look: warm paper or near-black, one orange accent, Space Grotesk for words and
/// JetBrains Mono for small upper-case labels. One place for the app, and for the keyboard bar and the
/// Live Activity when they take the same look.
enum Theme {
    // MARK: Colours

    static let ground = Color(light: 0xF4F3EF, dark: 0x0E0E10)
    static let text = Color(light: 0x131313, dark: 0xF4F3EF)
    static let secondary = Color(light: 0x5C5B56, dark: 0xA3A29C)
    static let hairline = Color(light: 0xD9D7CF, dark: 0x2A2A2E)
    /// The record button and the live waveform. As a fill only: as text it is too faint on either ground.
    static let accent = Color(light: 0xE8451F, dark: 0xE8451F)
    /// The accent where it is text.
    static let accentText = Color(light: 0xC2340F, dark: 0xFF7A5C)
    /// What stands on the accent.
    static let onAccent = Color(light: 0xFFFFFF, dark: 0xFFFFFF)
    /// The session is on.
    static let ready = Color(light: 0x1E7B3C, dark: 0x5BD083)
    /// Something went wrong.
    static let problem = Color(light: 0xB3261E, dark: 0xFF8A80)

    // MARK: Type

    enum Weight: CGFloat {
        case regular = 400, medium = 500, semibold = 600
    }

    /// Space Grotesk, growing with the user's text size the way `style` does.
    static func font(_ size: CGFloat, _ weight: Weight = .regular, relativeTo style: UIFont.TextStyle = .body) -> Font {
        // One variable font file holds every weight; "wght" is its only axis.
        let weightAxis = 0x7767_6874
        let descriptor = UIFontDescriptor(fontAttributes: [
            .name: "SpaceGrotesk-Light",
            UIFontDescriptor.AttributeName(rawValue: kCTFontVariationAttribute as String): [weightAxis: weight.rawValue],
        ])
        return scaled(UIFont(descriptor: descriptor, size: size), style)
    }

    /// JetBrains Mono, for the small labels. Write them in upper case and give them `labelTracking`.
    static func label(_ size: CGFloat = 12, relativeTo style: UIFont.TextStyle = .caption1) -> Font {
        scaled(UIFont(name: "JetBrainsMono-Medium", size: size) ?? .monospacedSystemFont(ofSize: size, weight: .medium), style)
    }

    /// About 0.08 em at the label's 12 points.
    static let labelTracking: CGFloat = 1

    private static func scaled(_ font: UIFont, _ style: UIFont.TextStyle) -> Font {
        Font(UIFontMetrics(forTextStyle: style).scaledFont(for: font))
    }
}

extension Color {
    /// A colour that follows the system's light or dark appearance. `0xRRGGBB`.
    init(light: UInt32, dark: UInt32) {
        self.init(uiColor: UIColor { traits in
            let hex = traits.userInterfaceStyle == .dark ? dark : light
            return UIColor(red: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255, blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
        })
    }
}

/// A small upper-case label in the monospaced face.
struct ThemeLabel: View {
    let text: String
    var color: Color = Theme.secondary

    init(_ text: String, color: Color = Theme.secondary) {
        self.text = text
        self.color = color
    }

    var body: some View {
        Text(text.uppercased())
            .font(Theme.label())
            .tracking(Theme.labelTracking)
            .foregroundStyle(color)
            // Read as the words, not as capitals spelled out.
            .accessibilityLabel(text)
    }
}
