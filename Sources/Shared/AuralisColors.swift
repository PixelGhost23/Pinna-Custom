import SwiftUI
import UIKit

/// Dynamic colours for the Gate 3 tokens: Light, Dark and Increase Contrast. Shared by the app and
/// the widget extension (which can't read the app's asset catalog), so they live in code.
extension UIColor {
    static func auralis(_ token: AuralisToken) -> UIColor {
        UIColor { traits in
            let pair = (traits.accessibilityContrast == .high ? token.highContrastHex : nil) ?? token.hex
            let hex = traits.userInterfaceStyle == .dark ? pair.dark : pair.light
            let c = AuralisToken.components(hex) ?? (0, 0, 0, 1)
            return UIColor(red: c.r, green: c.g, blue: c.b, alpha: c.a)
        }
    }
}

extension Color {
    static func auralis(_ token: AuralisToken) -> Color { Color(uiColor: .auralis(token)) }
}

/// Named shortcuts for the tokens used most.
enum AuralisColor {
    static let background = Color.auralis(.background)
    static let cell = Color.auralis(.cell)
    static let cell2 = Color.auralis(.cell2)
    static let separator = Color.auralis(.separator)
    static let label = Color.auralis(.label)
    static let secondaryLabel = Color.auralis(.secondaryLabel)
    static let tertiaryLabel = Color.auralis(.tertiaryLabel)
    static let accent = Color.auralis(.accent)
    static let accentSoft = Color.auralis(.accentSoft)
    static let onAccent = Color.auralis(.onAccent)
    static let experimental = Color.auralis(.experimental)
    static let destructive = Color.auralis(.destructive)
    static let switchOff = Color.auralis(.switchOff)
    static let segmentTrack = Color.auralis(.segmentTrack)
    static let segmentSelected = Color.auralis(.segmentSelected)
    static let keyRail = Color.auralis(.keyRail)
    static let keyOnLabel = Color.auralis(.keyOnLabel)
    static let highlight = Color.auralis(.highlight)
    static let rail = Color.auralis(.rail)
    static let glassBorder = Color.auralis(.glassBorder)

    /// Selected Material Key: machined metal.
    static let keyOn = LinearGradient(colors: [.auralis(.keyOnTop), .auralis(.keyOnBottom)], startPoint: .top, endPoint: .bottom)
    /// Hardware plate behind the earbuds and case.
    static let plate = LinearGradient(colors: [.auralis(.plateTop), .auralis(.plateBottom)], startPoint: .top, endPoint: .bottom)
}
