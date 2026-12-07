import SwiftUI
import UIKit

/// Shown in About and written into diagnostics headers. Auralis is built on Pinna (MIT).
enum AppInfo {
    static let name = "Auralis"
    static var version: String {
        let v = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?"
        let b = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "?"
        return "\(v) (\(b))"
    }

    /// New GitHub issue with the log filled in; the user reviews it before sending.
    /// Only the header and the last lines fit: GitHub cuts off long URLs.
    static func issueURL(log: String, title: String? = nil, intro: String = "**What happened?**\n\n", lines count: Int = 60) -> URL? {
        let lines = log.components(separatedBy: "\n")
        let excerpt = (lines.prefix(1) + lines.dropFirst().suffix(count)).joined(separator: "\n")
        guard var c = URLComponents(string: "https://github.com/ZASAonSK/Pinna/issues/new") else { return nil }
        c.queryItems = [URLQueryItem(name: "body", value: "\(intro)\n\n**Log**\n```\n\(excerpt)\n```\n")]
        if let title { c.queryItems?.append(URLQueryItem(name: "title", value: title)) }
        let query = c.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
        c.percentEncodedQuery = query
        return c.url
    }
}

/// Animations that match iOS 17's `.smooth` and fall back to a close
/// equivalent on iOS 16, so newer systems look exactly as before.
enum Motion {
    static var smooth: Animation { smooth(duration: 0.5) }
    static func smooth(duration: Double) -> Animation {
        if #available(iOS 17.0, *) { return .smooth(duration: duration) }
        return .spring(response: duration, dampingFraction: 1)
    }
}

extension View {
    /// `onChange` with the new value: the iOS 17 API where available, the
    /// iOS 16 one otherwise.
    @ViewBuilder
    func onValueChange<V: Equatable>(of value: V, perform action: @escaping (V) -> Void) -> some View {
        if #available(iOS 17.0, *) {
            self.onChange(of: value) { _, new in action(new) }
        } else {
            self.onChange(of: value, perform: action)
        }
    }
}

enum Haptics {
    static func tap() { UIImpactFeedbackGenerator(style: .light).impactOccurred() }
    static func select() { UISelectionFeedbackGenerator().selectionChanged() }
}
