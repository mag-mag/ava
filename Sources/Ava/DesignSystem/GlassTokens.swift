import SwiftUI

// MARK: - Ava Liquid Glass Design System Tokens
// Inspired by:
// 1. Lukas Horak — "Voice AI Assistant: Liquid Glass Button" (calm motion, pastel iridescent glass orb)
// 2. Iconly Pro / Piqo Studio — "UI Components" (crisp layered Liquid Glass cards, pills, specular rims)

public enum GlassTokens {
    // MARK: - Ambient Voice Aura Palette
    public static let auraPearl = Color(red: 1.00, green: 0.99, blue: 0.99)
    public static let auraRose = Color(red: 0.97, green: 0.65, blue: 0.80)
    public static let auraRoseDeep = Color(red: 0.93, green: 0.42, blue: 0.67)
    public static let auraLilac = Color(red: 0.75, green: 0.66, blue: 1.00)
    public static let auraLilacDeep = Color(red: 0.57, green: 0.45, blue: 0.98)
    public static let auraIce = Color(red: 0.56, green: 0.87, blue: 1.00)
    public static let auraIceDeep = Color(red: 0.28, green: 0.74, blue: 0.98)
    public static let auraMint = Color(red: 0.45, green: 0.92, blue: 0.76)
    public static let auraAmber = Color(red: 0.99, green: 0.80, blue: 0.42)

    // MARK: - Radii (Continuous Squircle System)
    public static let radiusXL: CGFloat = 28
    public static let radiusLG: CGFloat = 22
    public static let radiusMD: CGFloat = 16
    public static let radiusSM: CGFloat = 12
    public static let radiusXS: CGFloat = 8

    // MARK: - Spacing Scale
    public static let spaceXS: CGFloat = 6
    public static let spaceSM: CGFloat = 10
    public static let spaceMD: CGFloat = 16
    public static let spaceLG: CGFloat = 22
    public static let spaceXL: CGFloat = 30

    // MARK: - Specular Rim Gradients
    public static func specularRim(colorScheme: ColorScheme, intensity: Double = 1.0) -> LinearGradient {
        let topLead = (colorScheme == .dark ? 0.50 : 0.78) * intensity
        let mid = (colorScheme == .dark ? 0.06 : 0.14) * intensity
        let bottomTrail = (colorScheme == .dark ? 0.20 : 0.34) * intensity
        return LinearGradient(
            stops: [
                .init(color: .white.opacity(topLead), location: 0.0),
                .init(color: auraIce.opacity(mid * 1.4), location: 0.32),
                .init(color: .white.opacity(mid * 0.5), location: 0.55),
                .init(color: auraLilac.opacity(bottomTrail * 0.9), location: 0.82),
                .init(color: .white.opacity(bottomTrail), location: 1.0)
            ],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    public static func chromaticEdge(active: Bool, colorScheme: ColorScheme) -> LinearGradient {
        let alpha = active ? (colorScheme == .dark ? 0.55 : 0.65) : (colorScheme == .dark ? 0.18 : 0.25)
        return LinearGradient(
            colors: [
                auraRose.opacity(alpha),
                auraLilac.opacity(alpha * 0.9),
                auraIce.opacity(alpha),
                .white.opacity(alpha * 0.75)
            ],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    // MARK: - Calm Motion Springs
    public static let calmSpring = Animation.spring(response: 0.45, dampingFraction: 0.80)
    public static let snappyGlass = Animation.spring(response: 0.30, dampingFraction: 0.82)
    public static let gentleFade = Animation.easeInOut(duration: 0.28)
}

// MARK: - Automatic RTL / LTR Detection for Persian, Arabic, Hebrew, Urdu, Kurdish
public enum TextDirectionHelper {
    public static func isRightToLeft(text: String, languageCode: String? = nil) -> Bool {
        if let code = languageCode?.lowercased() {
            let base = code.split(separator: "-").first.map(String.init) ?? code
            if ["fa", "ar", "he", "ur", "ku", "ps", "yi", "sd"].contains(base) {
                // If user typed/spoke mostly Latin despite model, check text too when non-empty
                if text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    return true
                }
            }
        }
        var rtlCount = 0
        var ltrCount = 0
        for scalar in text.unicodeScalars {
            let v = scalar.value
            if (0x0590...0x08FF).contains(v) || (0xFB1D...0xFDFF).contains(v) || (0xFE70...0xFEFF).contains(v) {
                rtlCount += 1
            } else if (0x0041...0x007A).contains(v) || (0x00C0...0x024F).contains(v) || (0x0400...0x04FF).contains(v) {
                ltrCount += 1
            }
        }
        if rtlCount == 0 && ltrCount == 0 {
            if let code = languageCode?.lowercased() {
                let base = code.split(separator: "-").first.map(String.init) ?? code
                return ["fa", "ar", "he", "ur", "ku"].contains(base)
            }
            return false
        }
        return rtlCount >= ltrCount
    }

    public static func layoutDirection(for text: String, languageCode: String? = nil) -> LayoutDirection {
        isRightToLeft(text: text, languageCode: languageCode) ? .rightToLeft : .leftToRight
    }

    /// Wraps display-only SwiftUI Text strings in Unicode First-Strong/Directional Isolate markers
    /// (U+2067 RLI ... U+2069 PDI) so mixed Persian+English lines always keep true RTL paragraph order.
    /// Never used for clipboard/saved text—visual rendering only.
    public static func bidiDisplay(_ text: String, isRTL: Bool) -> String {
        guard !text.isEmpty else { return text }
        if isRTL {
            return "\u{2067}\(text)\u{2069}"
        } else {
            return "\u{2066}\(text)\u{2069}"
        }
    }
}
