import Foundation

// Presentation logic for Auralis that needs no UI framework and no Bluetooth: pure values in,
// display values out. Unit-tested by Tests/Auralis/main.swift (compiled with Sources/Protocol).
// Nothing here sends commands or changes stored data.

// MARK: - Navigation

/// The five tabs, in tab-bar order. Raw values are stored by @SceneStorage and used as deep-link hosts.
enum AuralisTab: String, CaseIterable, Hashable {
    case home, sound, controls, battery, settings
}

/// Pushed screens. Each tab keeps its own `[Route]` path.
enum Route: Hashable {
    case eqEditor(presetID: UUID?)
    case presets
    case profiles
    case profileEditor(UUID?)
    case ambient
    case noiseSettings
    case gestures
    case find
    case batteryHistory
    case notifications
    case devices
    case appearance
    case widgets
    case developer
    case lab
    case diagnostics
    case about
    case licences

    /// The tab bar hides on these to give the chart and the form the full height.
    var hidesTabBar: Bool {
        switch self {
        case .eqEditor, .profileEditor: return true
        default: return false
        }
    }
}

/// `auralis://<tab>/<screen>` links from widgets, the Live Activity and Shortcuts.
/// The app had no URL scheme before Auralis, so nothing older depends on one.
enum DeepLink {
    static let scheme = "auralis"

    static func parse(_ url: URL) -> (tab: AuralisTab, path: [Route])? {
        guard url.scheme?.lowercased() == scheme,
              let host = url.host?.lowercased(), let tab = AuralisTab(rawValue: host) else { return nil }
        let parts = url.pathComponents.filter { $0 != "/" }.map { $0.lowercased() }
        guard let first = parts.first else { return (tab, []) }
        let route: Route?
        switch (tab, first) {
        case (.sound, "eq"): route = .eqEditor(presetID: nil)
        case (.sound, "presets"): route = .presets
        case (.sound, "profiles"), (.home, "profiles"): route = .profiles
        case (.sound, "ambient"): route = .ambient
        case (.controls, "noise"): route = .noiseSettings
        case (.controls, "gestures"): route = .gestures
        case (.controls, "find"), (.home, "find"): route = .find
        case (.battery, "history"): route = .batteryHistory
        case (.battery, "notifications"), (.settings, "notifications"): route = .notifications
        case (.settings, "devices"), (.home, "devices"): route = .devices
        case (.settings, "appearance"): route = .appearance
        case (.settings, "widgets"): route = .widgets
        case (.settings, "diagnostics"): route = .diagnostics
        case (.settings, "about"): route = .about
        default: route = nil
        }
        return (tab, route.map { [$0] } ?? [])
    }

    static func url(_ tab: AuralisTab, _ screen: String? = nil) -> URL {
        URL(string: "\(scheme)://\(tab.rawValue)" + (screen.map { "/\($0)" } ?? ""))!
    }
}

// MARK: - Connection

/// What the connection banner and header show. Built from `LinkState` by `AuralisModel`.
enum ConnectionPhase: Equatable {
    case connected, connecting, searching, notPicked, batteryOnly, bluetoothOff, unauthorized

    var canControl: Bool { self == .connected }

    /// One line under the device name.
    var statusText: String {
        switch self {
        case .connected: return L("Connected")
        case .connecting: return L("Connecting…")
        case .searching: return L("Looking for earbuds…")
        case .notPicked: return L("Earbuds are not connected")
        case .batteryOnly: return L("Battery only")
        case .bluetoothOff: return L("Bluetooth is off")
        case .unauthorized: return L("No Bluetooth access")
        }
    }

    var bannerTitle: String? {
        switch self {
        case .connected: return nil
        case .connecting: return L("Reconnecting")
        case .searching, .notPicked: return L("Earbuds are not connected")
        case .batteryOnly: return L("This model can't be controlled")
        case .bluetoothOff: return L("Turn on Bluetooth")
        case .unauthorized: return L("Allow Bluetooth")
        }
    }

    var bannerMessage: String? {
        switch self {
        case .connected: return nil
        case .connecting: return L("One moment… If it takes long, open the case or put the earbuds in your ears.")
        case .searching, .notPicked:
            return L("Keep your earbuds near the phone (case open or in your ears) and pick them from the list. Next time Auralis connects on its own.")
        case .batteryOnly: return L("This device has no Samsung data channel. If these aren't your earbuds, choose others.")
        case .bluetoothOff: return L("Auralis needs Bluetooth to find your earbuds.")
        case .unauthorized: return L("Allow Bluetooth in Settings › Auralis.")
        }
    }

    /// Bluetooth off and permission denied are fixed in iOS Settings, not in the app.
    var opensSystemSettings: Bool { self == .bluetoothOff || self == .unauthorized }
}

// MARK: - Battery (reported values)

/// One battery column (left, right or case). Reported by the earbuds; never estimated or invented.
struct BatteryCellState: Equatable {
    let part: BatteryPart
    let value: Int?
    /// Shown, but no source confirmed it within `BatteryMerge.freshInterval` (120 s).
    let isLastKnown: Bool

    static let lowThreshold = LowBatteryWatch().threshold

    init(part: BatteryPart, value: Int?, fresh: Set<Int>) {
        self.part = part
        self.value = value
        isLastKnown = BatteryMerge.isLastKnown(value, role: part.mergeRole, fresh: fresh)
    }

    var isMissing: Bool { value == nil }
    var isLow: Bool { !isLastKnown && (value.map { $0 <= Self.lowThreshold } ?? false) }
    var numberText: String { value.map(String.init) ?? "—" }

    var title: String {
        switch part {
        case .left: return L("Left")
        case .right: return L("Right")
        case .caseLevel: return L("Case")
        }
    }

    /// Words under the number, so the state never relies on colour alone.
    var statusText: String? {
        if value == nil { return L("Not reported") }
        if isLastKnown { return L("Last known") }
        if isLow { return L("Low") }
        return nil
    }

    var accessibilityLabel: String {
        let title = part == .caseLevel ? L("Charging case") : (part == .left ? L("Left earbud") : L("Right earbud"))
        guard let value else { return title + ", " + L("not reported") }
        return title + ", " + L("%ld percent", value) + (isLastKnown ? ", " + L("last known") : (isLow ? ", " + L("low") : ""))
    }
}

extension BatteryPart {
    /// `BatteryMerge` role of this part.
    var mergeRole: Int {
        switch self {
        case .left: return BatteryMerge.left
        case .right: return BatteryMerge.right
        case .caseLevel: return BatteryMerge.caseRole
        }
    }
}

enum BatteryFreshness {
    /// "Updated just now" / "Updated 4 min ago" / "Waiting for a reading".
    static func updatedText(_ updated: Date?, now: Date = Date()) -> String {
        guard let updated else { return L("Waiting for a reading") }
        let age = max(0, now.timeIntervalSince(updated))
        if age < 60 { return L("Updated just now") }
        if age < 3600 { return L("Updated %ld min ago", Int(age / 60)) }
        if age < 86400 { return L("Updated %ld h ago", Int(age / 3600)) }
        return L("Updated %@", DateFormatter.localizedString(from: updated, dateStyle: .medium, timeStyle: .short))
    }

    /// Some value is shown but none of them is fresh: the plate shows "Showing the last reading".
    static func isStale(values: [Int?], fresh: Set<Int>) -> Bool {
        values.contains { $0 != nil } && fresh.isEmpty
    }
}

/// "5 h 30 min", rounded to 10 minutes (5 under an hour): an estimate, not a countdown.
enum DurationText {
    static func estimate(_ t: TimeInterval) -> String {
        let step: TimeInterval = t < 3600 ? 300 : 600
        let f = DateComponentsFormatter()
        f.unitsStyle = .abbreviated
        f.allowedUnits = [.hour, .minute]
        return f.string(from: max(step, (t / step).rounded() * step)) ?? ""
    }
}

// MARK: - Requested values

/// Outcome of the last write. A sent write only means iOS accepted the bytes: the earbuds never
/// confirm a setting over Bluetooth LE, so the UI says "Sent", never "Applied".
enum SendOutcome: Equatable {
    case idle
    case sent(Date)
    case notConnected
    case notSent

    var text: String? {
        switch self {
        case .idle: return nil
        case .sent: return L("Sent")
        case .notConnected: return L("Not sent: earbuds aren't connected")
        case .notSent: return L("Not sent")
        }
    }

    var isFailure: Bool { self == .notConnected || self == .notSent }
}

/// "Set by Auralis": a requested value the app last sent, as opposed to a reported reading.
enum ValueOrigin: Equatable {
    case reported
    case requested
    case notSetYet

    var caption: String {
        switch self {
        case .reported: return L("Reported by the earbuds")
        case .requested: return L("Set by Auralis")
        case .notSetYet: return L("Not set from Auralis yet")
        }
    }
}

enum LevelText {
    /// Stored levels are 0-based; shown as "3 of 5".
    static func of(_ value: Int, levels: Int) -> String {
        L("%ld of %ld", min(max(value, 0), max(levels - 1, 0)) + 1, levels)
    }
}

enum BalanceText {
    static let center = 16
    static let range = 0...32

    static func text(_ v: Int) -> String {
        if v == center { return L("Center") }
        let r = Int((Double(v) / 32 * 100).rounded())
        return L("Left %ld %% · Right %ld %%", 100 - r, r)
    }
}

enum VolumeText {
    /// VCS volume 0…255 as a percentage.
    static func percent(_ raw: Int) -> Int { Int((Double(max(0, min(255, raw))) / 255 * 100).rounded()) }
}

// MARK: - Profiles

enum ProfileMatch {
    /// True while the requested settings still equal what `profile` would set on `model`.
    /// A profile that sets nothing on this model never matches.
    static func matches(_ profile: ListeningProfile, settings: BudsSettings, model: BudsModel) -> Bool {
        let steps = profile.steps(for: model)
        guard !steps.isEmpty else { return false }
        var copy = settings
        for step in steps { step.update(&copy) }
        return copy == settings
    }

    enum State: Equatable { case none, active, changedSinceApplied }

    /// The profile last applied from Auralis is shown as active only while nothing changed since.
    static func state(of profile: ListeningProfile, activeID: UUID?, settings: BudsSettings, model: BudsModel) -> State {
        guard profile.id == activeID else { return .none }
        return matches(profile, settings: settings, model: model) ? .active : .changedSinceApplied
    }
}

// MARK: - Equalizer

enum EQMath {
    static let range = -10...10
    static var bandCount: Int { BudsCommand.customBands.count }

    /// Hardware takes whole steps −10…+10. A fractional UI value is rounded and clamped here;
    /// the command builder (`BudsCommand.customEqualizer`) is unchanged.
    static func quantize(_ value: Double) -> Int {
        Int(max(Double(range.lowerBound), min(Double(range.upperBound), value.rounded())))
    }

    /// Gain for a vertical position in a chart of `height` (top = +10, bottom = −10).
    static func gain(atY y: Double, height: Double) -> Double {
        guard height > 0 else { return 0 }
        let t = max(0, min(1, y / height))
        return 10 - t * 20
    }

    static func label(_ v: Int) -> String { v > 0 ? "+\(v)" : (v < 0 ? "−\(-v)" : "0") }

    /// Samsung preset curves for display only. Samsung doesn't publish them, so these are
    /// approximations (prototype values); they are never sent.
    static let approximatePresetCurves: [[Int]] = [
        [0, 0, 0, 0, 0, 0, 0, 0, 0],
        [5, 4, 3, 1, 0, 0, 0, 0, 0],
        [-1, -1, 0, 0, 0, -1, -2, -3, -3],
        [3, 2, 0, -1, -1, 0, 1, 2, 3],
        [-1, 0, 0, 1, 2, 3, 3, 2, 1],
        [0, 0, 0, 0, 0, 1, 2, 4, 5],
    ]

    /// Preset names in `0x86` payload order (custom is index 6 when the model has it).
    static func presetNames(for model: BudsModel) -> [String] {
        [L("Normal"), L("Bass boost"), L("Soft"), L("Dynamic"), L("Clear"), L("Treble boost")]
            + (model.has(.customEqualizer) ? [L("Custom")] : [])
    }
}

// MARK: - Capability gating

/// What the consumer screens may offer. Lab-only commands stay in Developer › Hardware lab.
enum ConsumerCapabilities {
    /// ANC strength is offered only where the model has more than one level (Buds4 Pro has 0).
    static func showsAncStrength(_ m: BudsModel) -> Bool { m.has(.ancLevel) && m.ancLevels > 1 }
    static func showsAmbientLevel(_ m: BudsModel) -> Bool { m.has(.ambientLevel) && m.ambientLevels > 1 }
    /// Swipe exists only in the Buds3 Pro touch layout. The Buds4 Pro 12-byte layout is lab only.
    static func showsSwipe(_ m: BudsModel) -> Bool { m.touchLayout == .advancedLighting }
    /// Pinch-and-hold on its own switch, except on the Buds3 Pro layout which keeps it on.
    static func showsHoldSwitch(_ m: BudsModel) -> Bool { m.touchLayout == .advanced }
    static func showsGestureDetail(_ m: BudsModel) -> Bool { m.touchLayout != .single }
    /// Hold modes are a choice only with more than two noise modes.
    static func showsHoldModes(_ m: BudsModel) -> Bool { m.has(.touchHold) && m.noiseModes.count > 2 }
    /// The 7-byte production layout is used everywhere outside the lab.
    static func touchLayoutName(_ m: BudsModel) -> String {
        switch m.touchLayout {
        case .single: return "1-byte"
        case .advanced: return "7-byte production"
        case .advancedLighting: return "Buds3 Pro (swipe, lights)"
        }
    }

    /// Buds4 Pro: whether the custom curve lives in preset slot 6 or 7 is unconfirmed (lab test
    /// `customPresetIndex`). The app keeps sending slot 6, as Phase 4 does, labelled Experimental.
    static func customEQSlotUnverified(_ m: BudsModel) -> Bool { m.id == "buds4pro" && m.has(.customEqualizer) }

    /// Lab probes that may change settings the app cannot restore. Never on consumer screens.
    static let labOnlyTests: Set<FeatureTest.Kind> = [
        .ancStrengthRaw, .customPresetIndex, .gestures12, .adaptiveEqualizer, .adaptiveVolume,
    ]

    /// Lab tests that need Developer › "Allow unverified commands" before they can be sent.
    static func needsUnverifiedPermission(_ test: FeatureTest) -> Bool {
        test.experimental || labOnlyTests.contains(test.kind)
    }
}

/// Hold actions for 0x92 (values as Phase 4 sends them).
enum HoldAction: Int, CaseIterable, Identifiable {
    case voiceAssistant = 1, noiseControl = 2, volume = 3
    var id: Int { rawValue }
    var title: String {
        switch self {
        case .voiceAssistant: return L("Voice assistant")
        case .noiseControl: return L("Noise control")
        case .volume: return L("Volume")
        }
    }
    static let displayOrder: [HoldAction] = [.noiseControl, .voiceAssistant, .volume]
}

// MARK: - Home layout

/// Auralis Home sections inside the stored Home layout (`pinna.home.cards`, an array of
/// `HomeCard` raw values). The stored format and key are unchanged: Phase 4 cards Auralis shows
/// elsewhere (volume, equalizer, menu) keep their place in the array, so an older build still
/// reads the same layout.
enum HomeSectionOrder {
    static let sections = ["battery", "noise", "profiles", "tiles"]

    static func visible(_ stored: [String]) -> [String] {
        var seen: Set<String> = []
        return stored.filter { sections.contains($0) && seen.insert($0).inserted }
    }

    static func hidden(_ stored: [String]) -> [String] { sections.filter { !stored.contains($0) } }

    /// Phase 4 had no Profiles section. Existing layouts get it once, after Noise control
    /// (or after Battery, or first), so updating never hides profiles from current users.
    static func introducingProfiles(_ stored: [String]) -> [String] {
        guard !stored.contains("profiles") else { return stored }
        var out = stored
        if let i = out.firstIndex(of: "noise") ?? out.firstIndex(of: "battery") {
            out.insert("profiles", at: i + 1)
        } else {
            out.insert("profiles", at: 0)
        }
        return out
    }

    /// Swaps `section` with the previous (up) or next visible section; other entries stay put.
    static func move(_ section: String, up: Bool, in stored: [String]) -> [String] {
        let order = visible(stored)
        guard let i = order.firstIndex(of: section) else { return stored }
        let j = up ? i - 1 : i + 1
        guard order.indices.contains(j),
              let a = stored.firstIndex(of: section), let b = stored.firstIndex(of: order[j]) else { return stored }
        var out = stored
        out.swapAt(a, b)
        return out
    }

    static func setVisible(_ section: String, _ on: Bool, in stored: [String]) -> [String] {
        guard sections.contains(section) else { return stored }
        if on {
            guard !stored.contains(section) else { return stored }
            var out = stored
            // Before the Phase 4 menu card, which always stays last.
            if let menu = out.firstIndex(of: "menu") { out.insert(section, at: menu) } else { out.append(section) }
            return out
        }
        return stored.filter { $0 != section }
    }
}
