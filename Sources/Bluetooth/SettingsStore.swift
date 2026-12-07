import Foundation
import Combine

// `BudsSettings` (the requested settings) lives in Sources/Protocol/BudsSettings.swift.

final class SettingsStore: ObservableObject {
    @Published private(set) var values = BudsSettings()
    @Published private(set) var findingBuds = false
    private let controller: BudsController
    private var modelID = BudsModel.unknown.id
    private var cancellables: Set<AnyCancellable> = []

    static let shared = SettingsStore(controller: .shared)

    init(controller: BudsController) {
        self.controller = controller
        controller.$model
            .map(\.id)
            .removeDuplicates()
            .sink { [weak self] id in self?.load(modelID: id) }
            .store(in: &cancellables)
    }

    var model: BudsModel { controller.model }

    private func key(_ id: String) -> String { "pinna.settings.\(id)" }

    private func load(modelID id: String) {
        modelID = id
        if let data = UserDefaults.standard.data(forKey: key(id)),
           let decoded = try? JSONDecoder().decode(BudsSettings.self, from: data) {
            values = decoded
        } else {
            values = BudsSettings()
        }
    }

    private func save() {
        if let data = try? JSONEncoder().encode(values) { UserDefaults.standard.set(data, forKey: key(modelID)) }
    }

    /// Sends the command and, if the write was issued, stores the new value.
    private func apply(_ command: BudsCommand, _ update: (inout BudsSettings) -> Void) {
        guard controller.send(command) else { return }
        update(&values)
        save()
        Haptics.tap()
    }

    // MARK: - Setters used by the UI

    func setNoise(_ mode: NoiseMode) {
        apply(.noise(mode)) { $0.noiseMode = mode }
        if values.noiseMode == mode {
            WidgetSync.shared.update { $0.noiseMode = mode.rawValue }
            refreshCustomEqualizerIfNeeded()
        }
    }
    /// Buds4 Pro drops the custom EQ table on a noise-control switch (GalaxyBudsClient), so the
    /// curve is sent again after Pinna's own switch. Switches made on the earbuds are not
    /// visible over Bluetooth LE. Experimental (PROTOCOL_EVIDENCE.md).
    private func refreshCustomEqualizerIfNeeded() {
        guard model.refreshesCustomEqualizerAfterNoiseChange, model.has(.customEqualizer),
              values.equalizer == BudsCommand.customPreset, values.customEqualizer != nil else { return }
        if controller.send(.customEqualizer(customBands)) { controller.send(.equalizer(BudsCommand.customPreset)) }
    }
    func setAncLevel(_ v: Int) { apply(.ancLevel(v, levels: model.ancLevels)) { $0.ancLevel = v } }
    func setAmbientLevel(_ v: Int) { apply(.ambientLevel(v, levels: model.ambientLevels)) { $0.ambientLevel = v } }
    func setVoiceDetect(_ on: Bool) { apply(.voiceDetect(on)) { $0.voiceDetect = on } }
    func setVoiceDetectTimeout(_ t: VoiceDetectTimeout) { apply(.voiceDetectTimeout(t)) { $0.voiceDetectTimeout = t } }
    func setSirenDetect(_ on: Bool) { apply(.sirenDetect(on)) { $0.sirenDetect = on } }
    var ambientCustomization: AmbientCustomization { values.ambientCustomization ?? AmbientCustomization() }
    func setAmbientCustomization(_ a: AmbientCustomization) { apply(.customizeAmbient(a)) { $0.ambientCustomization = a } }
    func setAncOneEarbud(_ on: Bool) { apply(.ancOneEarbud(on, padded: model.paddedAncOneEarbud)) { $0.ancOneEarbud = on } }
    func setEqualizer(_ v: Int) {
        if v == BudsCommand.customPreset { setCustomEqualizer(customBands); return }
        apply(.equalizer(v)) { $0.equalizer = v }
    }
    var customBands: [Int] { values.customEqualizer ?? Array(repeating: 0, count: BudsCommand.customBands.count) }
    /// Like Samsung's app: send the curve, then select the custom preset.
    func setCustomEqualizer(_ bands: [Int]) {
        guard controller.send(.customEqualizer(bands)) else { return }
        controller.send(.equalizer(BudsCommand.customPreset))
        values.customEqualizer = bands
        values.equalizer = BudsCommand.customPreset
        save()
        Haptics.tap()
    }
    func setBalance(_ v: Int) { apply(.balance(v)) { $0.balance = v } }
    func setSidetone(_ on: Bool) { apply(.sidetone(on)) { $0.sidetone = on } }
    func setGamingMode(_ on: Bool) { apply(.gamingMode(on)) { $0.gamingMode = on } }
    func setPauseMedia(_ on: Bool) { apply(.pauseMediaOnRemove(on)) { $0.pauseMediaOnRemove = on } }
    func setInEarCalls(_ on: Bool) { apply(.inEarCalls(on)) { $0.inEarCalls = on } }
    func setSeamless(_ on: Bool) { apply(.seamless(on)) { $0.seamless = on } }
    func setNeckStretch(_ on: Bool) { apply(.neckStretch(on)) { $0.neckStretch = on } }
    func setEdgeVolume(_ on: Bool) { apply(.edgeVolume(on)) { $0.edgeVolume = on } }
    static let defaultHoldModes: Set<NoiseMode> = [.anc, .ambient]
    func holdModes(left: Bool) -> Set<NoiseMode> {
        (left ? values.holdModesLeft : values.holdModesRight) ?? Self.defaultHoldModes
    }
    func setHoldModes(left: Set<NoiseMode>, right: Set<NoiseMode>) {
        apply(.touchHoldNoiseModes(left: left, right: right)) { $0.holdModesLeft = left; $0.holdModesRight = right }
    }
    func setHold(left: Int, right: Int) { apply(.touchHold(left: left, right: right)) { $0.holdLeft = left; $0.holdRight = right } }
    func setTouch(_ t: TouchSettings) { apply(.touch(t, layout: model.touchLayout)) { $0.touch = t } }

    /// Sends a listening profile; each setting that was sent is recorded as requested.
    /// Returns how many commands were sent and how many failed.
    @discardableResult
    func applyProfile(_ profile: ListeningProfile) -> (sent: Int, failed: Int) {
        var v = values
        let result = profile.apply(for: model, to: &v) { controller.send($0) }
        if result.sent > 0 {
            values = v
            save()
            if let mode = v.noiseMode { WidgetSync.shared.update { $0.noiseMode = mode.rawValue } }
            Haptics.tap()
        }
        return result
    }

    func toggleFind() {
        let start = !findingBuds
        if controller.send(.find(start)) {
            findingBuds = start
            Haptics.tap()
        }
    }

    func resetStored() {
        values = BudsSettings()
        UserDefaults.standard.removeObject(forKey: key(modelID))
    }
}
