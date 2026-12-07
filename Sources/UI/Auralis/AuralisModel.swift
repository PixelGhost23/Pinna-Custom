import Combine
import SwiftUI
import UIKit

/// Thin adapter between the Auralis views and the existing stores. It owns no Bluetooth and no
/// user data: it reads `BudsController`, `SettingsStore`, `ProfileStore`, `BatteryHistoryStore`
/// and `HomeLayout` (all the shared instances) and forwards actions to their existing methods.
///
/// State categories stay apart: connection (`phase`), reported values (`cell(_:)`, `volume`),
/// freshness (`batteryFooter`, `batteryStale`), requested values (`settings`), send outcomes
/// (`sendOutcome`), capabilities (`budsModel`), local preferences and estimates (`history`).
final class AuralisModel: ObservableObject {
    static let shared = AuralisModel()

    enum Keys {
        static let activeProfile = "auralis.activeProfile"
        static let developerMode = "auralis.developerMode"
        static let allowUnverified = "auralis.allowUnverified"
    }

    let buds: BudsController
    let store: SettingsStore
    let profiles: ProfileStore
    let history: BatteryHistoryStore
    let layout: HomeLayout

    /// Result of the last write. Cleared after a moment; never replayed.
    @Published private(set) var sendOutcome: SendOutcome = .idle
    @Published private(set) var toast: String?
    /// The Add earbuds sheet (device picker).
    @Published var showAddEarbuds = false

    /// Listening profile last applied from Auralis (local preference).
    @Published var activeProfileID: UUID? {
        didSet { UserDefaults.standard.set(activeProfileID?.uuidString, forKey: Keys.activeProfile) }
    }
    @Published var developerMode: Bool {
        didSet {
            UserDefaults.standard.set(developerMode, forKey: Keys.developerMode)
            if !developerMode { allowUnverified = false }
        }
    }
    /// Developer › Allow unverified commands: unlocks the lab's unconfirmed tests.
    @Published var allowUnverified: Bool {
        didSet { UserDefaults.standard.set(allowUnverified, forKey: Keys.allowUnverified) }
    }
    @Published var finish: EarbudFinish {
        didSet { UserDefaults.standard.set(finish.rawValue, forKey: EarbudFinish.storageKey) }
    }
    @Published var appearance: AppearancePreference {
        didSet { UserDefaults.standard.set(appearance.rawValue, forKey: AppearancePreference.storageKey) }
    }

    private var cancellables: Set<AnyCancellable> = []
    private var clearOutcome: DispatchWorkItem?
    private var clearToast: DispatchWorkItem?

    init(buds: BudsController = .shared, store: SettingsStore = .shared, profiles: ProfileStore = .shared,
         history: BatteryHistoryStore = .shared, layout: HomeLayout = .shared) {
        self.buds = buds
        self.store = store
        self.profiles = profiles
        self.history = history
        self.layout = layout
        let d = UserDefaults.standard
        activeProfileID = d.string(forKey: Keys.activeProfile).flatMap(UUID.init(uuidString:))
        let dev = d.bool(forKey: Keys.developerMode)
        developerMode = dev
        allowUnverified = dev && d.bool(forKey: Keys.allowUnverified)
        finish = d.string(forKey: EarbudFinish.storageKey).flatMap(EarbudFinish.init(rawValue:)) ?? .graphite
        appearance = d.string(forKey: AppearancePreference.storageKey).flatMap(AppearancePreference.init(rawValue:)) ?? .system

        // Re-render when any store changes. The stores keep publishing exactly as before.
        let changes: [AnyPublisher<Void, Never>] = [
            buds.objectWillChange.map { _ in () }.eraseToAnyPublisher(),
            store.objectWillChange.map { _ in () }.eraseToAnyPublisher(),
            profiles.objectWillChange.map { _ in () }.eraseToAnyPublisher(),
            history.objectWillChange.map { _ in () }.eraseToAnyPublisher(),
            layout.objectWillChange.map { _ in () }.eraseToAnyPublisher(),
        ]
        Publishers.MergeMany(changes)
            .sink { [weak self] in self?.objectWillChange.send() }
            .store(in: &cancellables)
    }

    // MARK: - Device and connection

    var budsModel: BudsModel { buds.model }
    var settings: BudsSettings { store.values }
    var canControl: Bool { buds.canControl }
    var deviceTitle: String { buds.deviceName ?? buds.model.name }
    /// Nothing picked and nothing found: Home shows "Add your earbuds".
    var hasNoEarbuds: Bool { !buds.hasKnownDevice && buds.deviceName == nil && buds.state != .ready && buds.state != .connecting }

    var phase: ConnectionPhase {
        switch buds.state {
        case .ready: return .connected
        case .connecting: return .connecting
        case .searching: return buds.waitingForPick ? .notPicked : .searching
        case .noControlPath: return .batteryOnly
        case .bluetoothOff: return .bluetoothOff
        case .unauthorized: return .unauthorized
        }
    }

    func openSystemSettings() {
        if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
    }

    // MARK: - Reported values

    func cell(_ part: BatteryPart) -> BatteryCellState {
        let b = buds.battery
        let value: Int?
        switch part {
        case .left: value = b.left
        case .right: value = b.right
        case .caseLevel: value = b.caseLevel
        }
        return BatteryCellState(part: part, value: value, fresh: b.fresh)
    }

    var batteryFooter: String { BatteryFreshness.updatedText(buds.battery.updated) }
    var batteryStale: Bool {
        BatteryFreshness.isStale(values: [buds.battery.left, buds.battery.right, buds.battery.caseLevel], fresh: buds.battery.fresh)
    }

    /// Earbud volume reported over LE Audio (VCS), 0…255; nil when the earbuds don't offer it.
    var volume: Int? { buds.volume }

    // MARK: - Sending

    /// Runs one existing store action and records whether a write was issued. A write that was
    /// issued is "Sent": the earbuds never confirm a setting over Bluetooth LE.
    func send(_ action: () -> Void) {
        guard buds.canControl else {
            report(.notConnected)
            showToast(L("Earbuds aren't connected. Nothing was sent."))
            return
        }
        let before = buds.log.last?.id
        action()
        let added = buds.log.reversed().prefix { $0.id != before }
        report(added.contains { $0.text.hasPrefix("→") } ? .sent(Date()) : .notSent)
    }

    private func report(_ outcome: SendOutcome) {
        sendOutcome = outcome
        if let text = outcome.text { Announcer.say(text) }
        clearOutcome?.cancel()
        let item = DispatchWorkItem { [weak self] in self?.sendOutcome = .idle }
        clearOutcome = item
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.8, execute: item)
    }

    func showToast(_ text: String) {
        toast = text
        Announcer.say(text)
        clearToast?.cancel()
        let item = DispatchWorkItem { [weak self] in self?.toast = nil }
        clearToast = item
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.9, execute: item)
    }

    /// "Sent" for the section header of the control that was just used.
    var sentStatus: String? { sendOutcome.text }

    // MARK: - Requested settings (forwarded to SettingsStore)

    func setNoise(_ m: NoiseMode) { send { store.setNoise(m) } }
    func setAncLevel(_ v: Int) { send { store.setAncLevel(v) } }
    func setAmbientLevel(_ v: Int) { send { store.setAmbientLevel(v) } }
    func setVoiceDetect(_ on: Bool) { send { store.setVoiceDetect(on) } }
    func setVoiceDetectTimeout(_ t: VoiceDetectTimeout) { send { store.setVoiceDetectTimeout(t) } }
    func setSirenDetect(_ on: Bool) { send { store.setSirenDetect(on) } }
    func setAmbientCustomization(_ a: AmbientCustomization) { send { store.setAmbientCustomization(a) } }
    func setAncOneEarbud(_ on: Bool) { send { store.setAncOneEarbud(on) } }
    func setEqualizer(_ v: Int) { send { store.setEqualizer(v) } }
    func setCustomEqualizer(_ bands: [Int]) { send { store.setCustomEqualizer(bands) } }
    func setBalance(_ v: Int) { send { store.setBalance(v) } }
    func setSidetone(_ on: Bool) { send { store.setSidetone(on) } }
    func setGamingMode(_ on: Bool) { send { store.setGamingMode(on) } }
    func setPauseMedia(_ on: Bool) { send { store.setPauseMedia(on) } }
    func setInEarCalls(_ on: Bool) { send { store.setInEarCalls(on) } }
    func setSeamless(_ on: Bool) { send { store.setSeamless(on) } }
    func setNeckStretch(_ on: Bool) { send { store.setNeckStretch(on) } }
    func setEdgeVolume(_ on: Bool) { send { store.setEdgeVolume(on) } }
    func setHold(left: Int, right: Int) { send { store.setHold(left: left, right: right) } }
    func setHoldModes(left: Set<NoiseMode>, right: Set<NoiseMode>) { send { store.setHoldModes(left: left, right: right) } }
    func updateTouch(_ change: (inout TouchSettings) -> Void) {
        var t = store.values.touch
        change(&t)
        send { store.setTouch(t) }
    }
    func toggleFind() { send { store.toggleFind() } }
    var findingBuds: Bool { store.findingBuds }

    // MARK: - Volume (reported and requested through VCS)

    func setVolume(_ raw: Int) { send { buds.setVolume(raw) } }
    func stepVolume(up: Bool) { send { buds.stepVolume(up: up) } }

    // MARK: - Profiles

    func profileState(_ p: ListeningProfile) -> ProfileMatch.State {
        ProfileMatch.state(of: p, activeID: activeProfileID, settings: store.values, model: buds.model)
    }

    var activeProfile: ListeningProfile? {
        profiles.profiles.first { profileState($0) == .active }
    }

    func applyProfile(_ p: ListeningProfile) {
        guard buds.canControl else {
            report(.notConnected)
            showToast(L("Earbuds aren't connected. Nothing was sent."))
            return
        }
        let total = p.steps(for: buds.model).count
        let result = store.applyProfile(p)
        if result.sent > 0 { activeProfileID = p.id }
        report(result.sent > 0 ? .sent(Date()) : .notSent)
        showToast(L("Sent %ld of %ld settings", result.sent, total))
    }

    // MARK: - Equalizer

    var presetNames: [String] { EQMath.presetNames(for: buds.model) }
    var equalizerName: String {
        let names = presetNames
        let i = store.values.equalizer
        return names.indices.contains(i) ? names[i] : L("Custom")
    }
    /// Curve drawn for the selected preset: the saved curve for Custom, an approximation otherwise.
    var equalizerCurve: [Int] {
        let i = store.values.equalizer
        if i == BudsCommand.customPreset { return store.customBands }
        return EQMath.approximatePresetCurves.indices.contains(i) ? EQMath.approximatePresetCurves[i] : EQMath.approximatePresetCurves[0]
    }

    // MARK: - Developer

    var developerToolsEnabled: Bool { developerMode }
}
