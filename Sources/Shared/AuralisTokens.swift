import Foundation

/// Approved Gate 3 colour tokens, copied exactly from `design/auralis-gate3/tokens/tokens.json`.
/// Foundation only, so the values are unit-tested against that file (Tests/Auralis) and shared by
/// the app and the widget extension. `AuralisColors.swift` turns them into dynamic colours.
///
/// Hex strings are `#RRGGBB` or `#RRGGBBAA`. Gradient tokens (`keyOn`, `plate`) are split into
/// their top and bottom stops. The `highContrastHex` values are the Increase Contrast variants the
/// spec asks for ("secondary and tertiary one step towards label"); they are not in tokens.json.
enum AuralisToken: String, CaseIterable {
    case background, cell, cell2, separator, label, secondaryLabel, tertiaryLabel
    case accent, accentSoft, onAccent, experimental, destructive
    case switchOff, segmentTrack, segmentSelected, keyRail, keyOnTop, keyOnBottom, keyOnLabel
    case plateTop, plateBottom, highlight, rail, glassBorder

    /// (dark, light)
    var hex: (dark: String, light: String) {
        switch self {
        case .background: return ("#0B0C0E", "#F2F3F5")
        case .cell: return ("#18191C", "#FFFFFF")
        case .cell2: return ("#222428", "#EEF0F2")
        case .separator: return ("#FFFFFF14", "#12141714")          // rgba(…, 0.08)
        case .label: return ("#F2F4F5", "#121417")
        case .secondaryLabel: return ("#A2AAB1", "#5E666D")
        case .tertiaryLabel: return ("#848C93", "#687077")
        case .accent: return ("#5BD3E3", "#087482")
        case .accentSoft: return ("#5BD3E329", "#0874821A")        // 0.16 / 0.10
        case .onAccent: return ("#062A2F", "#FFFFFF")
        case .experimental: return ("#F0B45A", "#9A5B00")
        case .destructive: return ("#FF6B5E", "#C9372C")
        case .switchOff: return ("#3A3D42", "#E2E4E7")
        case .segmentTrack: return ("#26282C", "#E6E8EB")
        case .segmentSelected: return ("#4A4E54", "#FFFFFF")
        case .keyRail: return ("#141518", "#FFFFFF")
        case .keyOnTop: return ("#F4F6F7", "#2C3136")
        case .keyOnBottom: return ("#C9CED3", "#121417")
        case .keyOnLabel: return ("#121417", "#F4F6F7")
        case .plateTop: return ("#1C1E21", "#FFFFFF")
        case .plateBottom: return ("#141518", "#F7F8F9")
        case .highlight: return ("#FFFFFF0F", "#FFFFFFE6")          // 0.06 / 0.9
        case .rail: return ("#08090A", "#E9EBEE")
        case .glassBorder: return ("#FFFFFF1A", "#12141714")        // 0.10 / 0.08
        }
    }

    /// Increase Contrast variant, where it differs.
    var highContrastHex: (dark: String, light: String)? {
        switch self {
        case .secondaryLabel: return ("#C6CCD1", "#40474D")
        case .tertiaryLabel: return ("#A9B0B6", "#4E565C")
        case .separator: return ("#FFFFFF33", "#12141733")
        case .accent: return ("#86E4F0", "#065C67")
        case .experimental: return ("#F7C97F", "#7A4800")
        case .destructive: return ("#FF8F85", "#A82A20")
        default: return nil
        }
    }

    /// Red, green, blue, alpha in 0…1, or nil for a malformed string.
    static func components(_ hex: String) -> (r: Double, g: Double, b: Double, a: Double)? {
        guard hex.hasPrefix("#") else { return nil }
        let digits = String(hex.dropFirst())
        guard digits.count == 6 || digits.count == 8, let value = UInt64(digits, radix: 16) else { return nil }
        let full = digits.count == 6 ? (value << 8) | 0xFF : value
        return (Double((full >> 24) & 0xFF) / 255, Double((full >> 16) & 0xFF) / 255,
                Double((full >> 8) & 0xFF) / 255, Double(full & 0xFF) / 255)
    }
}
