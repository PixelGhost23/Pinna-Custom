import SwiftUI

/// Cards the Home screen can show, in the user's order. Raw values are stored in
/// `pinna.home.cards`; keep them unchanged so saved layouts stay valid.
enum HomeCard: String, CaseIterable, Identifiable {
    case battery, volume, noise, equalizer, tiles, menu
    /// Added in Auralis. Older builds skip unknown raw values when they read the layout.
    case profiles

    var id: String { rawValue }

    var title: String {
        switch self {
        case .battery: return L("Battery")
        case .volume: return L("Earbud volume")
        case .noise: return L("Noise control")
        case .equalizer: return L("Equalizer")
        case .tiles: return L("Quick tiles")
        case .menu: return L("Settings")
        case .profiles: return L("Profiles")
        }
    }

    /// The Phase 4 settings menu card stays in the stored layout for older builds.
    var canHide: Bool { self != .menu }

    static let defaultOrder: [HomeCard] = [.battery, .volume, .noise, .profiles, .tiles, .menu]

    /// The sections Auralis Home shows and Settings › Appearance › Home layout edits.
    static let auralisSections: [HomeCard] = HomeSectionOrder.sections.compactMap(HomeCard.init(rawValue:))
}

/// Visible cards and their order, stored locally (`pinna.home.cards`, unchanged format).
final class HomeLayout: ObservableObject {
    static let shared = HomeLayout()
    private static let key = "pinna.home.cards"
    /// Set once the Profiles section has been introduced into an existing layout.
    private static let profilesIntroducedKey = "auralis.home.profilesIntroduced"

    @Published var visible: [HomeCard] {
        didSet { UserDefaults.standard.set(visible.map(\.rawValue), forKey: Self.key) }
    }

    var hidden: [HomeCard] { HomeCard.allCases.filter { !visible.contains($0) } }

    private init() {
        let defaults = UserDefaults.standard
        var raw = defaults.stringArray(forKey: Self.key) ?? []
        if !raw.isEmpty, !defaults.bool(forKey: Self.profilesIntroducedKey) {
            raw = HomeSectionOrder.introducingProfiles(raw)
        }
        defaults.set(true, forKey: Self.profilesIntroducedKey)
        var cards = raw.compactMap(HomeCard.init(rawValue:))
        if cards.isEmpty { cards = HomeCard.defaultOrder }
        if !cards.contains(.menu) { cards.append(.menu) }
        visible = cards
    }

    // MARK: Auralis sections

    /// Auralis Home sections in the user's order.
    var sections: [HomeCard] { HomeSectionOrder.visible(visible.map(\.rawValue)).compactMap(HomeCard.init(rawValue:)) }
    func isShown(_ card: HomeCard) -> Bool { visible.contains(card) }

    func move(_ card: HomeCard, up: Bool) {
        apply(HomeSectionOrder.move(card.rawValue, up: up, in: visible.map(\.rawValue)))
    }

    func setShown(_ card: HomeCard, _ on: Bool) {
        apply(HomeSectionOrder.setVisible(card.rawValue, on, in: visible.map(\.rawValue)))
    }

    private func apply(_ raw: [String]) {
        let cards = raw.compactMap(HomeCard.init(rawValue:))
        if cards != visible { visible = cards }
    }

    // MARK: Phase 4 API (kept)

    func show(_ card: HomeCard) {
        guard !visible.contains(card) else { return }
        visible.append(card)
    }

    func hide(_ card: HomeCard) {
        guard card.canHide else { return }
        visible.removeAll { $0 == card }
    }

    func reset() { visible = HomeCard.defaultOrder }
}
