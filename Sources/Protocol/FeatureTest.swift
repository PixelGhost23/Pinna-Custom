import Foundation

/// One check of the guided test in Diagnostics. Titles and labels are English
/// localisation keys: shown through `L()`, reported to GitHub in English.
struct FeatureTest: Identifiable {
    enum Kind: String {
        case battery, volume, anc, ambient, adaptive, ancLevel, ambientLevel, voiceDetect, ancOneEarbud
        case equalizer, customEqualizer, balance, sidetone, gamingMode, pauseMedia, inEarCalls
        case gestures, tap, doubleTap, tripleTap, hold, swipe, callsDoubleTap, callsHold, lighting
        case touchHold, touchHoldModes, edgeVolume, seamless, neckStretch, find
        // Phase 4 lab probes (Buds4 Pro, experimental; see PROTOCOL_EVIDENCE.md)
        case sirenDetect, voiceDetectTimeout, ambientCustomize, adaptiveEqualizer, adaptiveVolume
        case ancStrengthRaw, customPresetIndex, gestures12
    }
    struct Step {
        let label: String
        let commands: [BudsCommand]
        init(_ label: String, _ commands: BudsCommand...) { self.label = label; self.commands = commands }
    }

    let kind: Kind
    let title: String
    var hint: String?
    /// Empty for values the app only reads.
    var steps: [Step] = []
    /// New for this model and not yet confirmed on hardware.
    var experimental = false
    /// Shown before a step is sent; the tester must confirm it (English key).
    var warning: String?
    var id: String { kind.rawValue }

    /// Everything that can be tested on `m`.
    static func all(for m: BudsModel) -> [FeatureTest] {
        let reading = "Check that the value in the app is correct."
        let call = "Test during a call."
        var tests = [FeatureTest(kind: .battery, title: "Battery", hint: reading),
                     FeatureTest(kind: .volume, title: "Earbud volume", hint: reading)]
        func add(_ kind: Kind, _ title: String, hint: String? = nil, _ steps: Step...) {
            tests.append(FeatureTest(kind: kind, title: title, hint: hint, steps: steps))
        }
        func toggle(_ feature: Feature, _ kind: Kind, _ title: String, hint: String? = nil, _ command: (Bool) -> BudsCommand) {
            if m.has(feature) { add(kind, title, hint: hint, Step("On", command(true)), Step("Off", command(false))) }
        }
        func noise(_ mode: NoiseMode, _ kind: Kind, _ title: String) {
            if m.noiseModes.contains(mode) { add(kind, title, Step("On", .noise(mode)), Step("Off", .noise(.off))) }
        }
        noise(.anc, .anc, "ANC")
        noise(.ambient, .ambient, "Ambient")
        noise(.adaptive, .adaptive, "Adaptive")
        if m.has(.ancLevel) {
            add(.ancLevel, "Cancelling strength",
                Step("Low", .noise(.anc), .ancLevel(0, levels: m.ancLevels)),
                Step("High", .noise(.anc), .ancLevel(m.ancLevels - 1, levels: m.ancLevels)))
        }
        if m.has(.ambientLevel) {
            add(.ambientLevel, "Ambient volume",
                Step("Low", .noise(.ambient), .ambientLevel(0, levels: m.ambientLevels)),
                Step("High", .noise(.ambient), .ambientLevel(m.ambientLevels - 1, levels: m.ambientLevels)))
        }
        toggle(.voiceDetect, .voiceDetect, "Voice detect", BudsCommand.voiceDetect)
        toggle(.ancOneEarbud, .ancOneEarbud, "With one earbud") { .ancOneEarbud($0, padded: m.paddedAncOneEarbud) }
        if m.has(.equalizer) {
            add(.equalizer, "Equalizer", Step("Bass boost", .equalizer(1)), Step("Treble boost", .equalizer(5)))
        }
        if m.has(.customEqualizer) {
            let bass = [10, 10, 10, 0, 0, 0, -10, -10, -10]
            add(.customEqualizer, "Custom",
                Step("Bass boost", .customEqualizer(bass), .equalizer(BudsCommand.customPreset)),
                Step("Treble boost", .customEqualizer(bass.reversed()), .equalizer(BudsCommand.customPreset)))
        }
        if m.has(.balance) { add(.balance, "Balance", Step("Left", .balance(0)), Step("Right", .balance(32))) }
        toggle(.sidetone, .sidetone, "Ambient sound during calls", hint: call, BudsCommand.sidetone)
        toggle(.gamingMode, .gamingMode, "Game mode", BudsCommand.gamingMode)
        toggle(.inEarDetection, .pauseMedia, "Pause when removed", BudsCommand.pauseMediaOnRemove)
        toggle(.inEarDetection, .inEarCalls, "Calls to earbuds", hint: call, BudsCommand.inEarCalls)
        if m.has(.touchLock) {
            func gesture(_ kind: Kind, _ title: String, hint: String? = nil, _ key: WritableKeyPath<TouchSettings, Bool>) {
                toggle(.touchLock, kind, title, hint: hint) { on in
                    var t = TouchSettings()
                    t[keyPath: key] = on
                    return .touch(t, layout: m.touchLayout)
                }
            }
            gesture(.gestures, "Gestures", \.enabled)
            if m.touchLayout != .single {
                gesture(.tap, "Pinch", \.tap)
                gesture(.doubleTap, "Double pinch", \.doubleTap)
                gesture(.tripleTap, "Triple pinch", \.tripleTap)
                if m.touchLayout == .advanced { gesture(.hold, "Pinch and hold", \.hold) }
                if m.touchLayout == .advancedLighting { gesture(.swipe, "Swipe", \.swipe) }
                gesture(.callsDoubleTap, "Double pinch", hint: call, \.callsDoubleTap)
                gesture(.callsHold, "Pinch and hold", hint: call, \.callsHold)
            }
        }
        if m.has(.lighting) {
            var steady = TouchSettings(), breathing = TouchSettings()
            steady.lighting = 1; breathing.lighting = 3
            add(.lighting, "Lights", Step("Steady", .touch(steady, layout: m.touchLayout)),
                Step("Breathing", .touch(breathing, layout: m.touchLayout)))
        }
        if m.has(.touchHold) {
            add(.touchHold, "Pinch and hold actions", Step("Noise control", .touchHold(left: 2, right: 2)),
                Step("Volume", .touchHold(left: 3, right: 3)))
            if m.noiseModes.count > 2 {
                add(.touchHoldModes, "Switches between", hint: "Then pinch and hold an earbud.",
                    Step("Off + ANC", .touchHold(left: 2, right: 2), .touchHoldNoiseModes(left: [.off, .anc], right: [.off, .anc])),
                    Step("Off + Ambient", .touchHold(left: 2, right: 2), .touchHoldNoiseModes(left: [.off, .ambient], right: [.off, .ambient])))
            }
        }
        toggle(.edgeVolume, .edgeVolume, "Double-tap edge for volume", BudsCommand.edgeVolume)
        toggle(.seamless, .seamless, "Seamless switching", BudsCommand.seamless)
        toggle(.neckStretch, .neckStretch, "Neck stretch reminder", BudsCommand.neckStretch)
        if m.has(.findMyBuds) {
            add(.find, "Find earbuds", hint: "Take the earbuds out of your ears first – the sound is loud.",
                Step("Start", .find(true)), Step("Stop", .find(false)))
        }
        if m.id == "buds4pro" { tests += buds4ProLab(m) }
        return tests
    }

    /// Experimental Buds4 Pro probes. Every command comes from GalaxyBudsClient evidence and is
    /// in `CommandSafety.allowed`; nothing is sent until the tester taps a step.
    private static func buds4ProLab(_ m: BudsModel) -> [FeatureTest] {
        func lab(_ kind: Kind, _ title: String, hint: String? = nil, warning: String? = nil, _ steps: Step...) -> FeatureTest {
            FeatureTest(kind: kind, title: title, hint: hint, steps: steps, experimental: true, warning: warning)
        }
        var custom = AmbientCustomization(); custom.enabled = true
        custom.left = AmbientCustomization.maxSide; custom.right = 0; custom.tone = AmbientCustomization.maxTone
        let bass = [10, 10, 10, 0, 0, 0, -10, -10, -10]
        var pinchOff = TouchSettings(); pinchOff.tap = false
        return [
            lab(.sirenDetect, "Siren detect", hint: "Play a siren sound near the earbuds.",
                Step("On", .sirenDetect(true)), Step("Off", .sirenDetect(false))),
            lab(.voiceDetectTimeout, "Voice detect ends after", hint: "Turn on Voice detect, speak, then time how long ambient sound stays on.",
                Step("5 s", .voiceDetect(true), .voiceDetectTimeout(.seconds5)),
                Step("10 s", .voiceDetect(true), .voiceDetectTimeout(.seconds10)),
                Step("15 s", .voiceDetect(true), .voiceDetectTimeout(.seconds15))),
            lab(.ambientCustomize, "Customize ambient sound", hint: "On: left louder, right quiet, brightest tone.",
                Step("On", .noise(.ambient), .customizeAmbient(custom)), Step("Off", .customizeAmbient(AmbientCustomization()))),
            lab(.adaptiveEqualizer, "Adaptive EQ", hint: "The earbuds can't report this setting; finish on the value you want.",
                Step("On", .adaptiveEqualizer(true)), Step("Off", .adaptiveEqualizer(false))),
            lab(.adaptiveVolume, "Adaptive volume", hint: "The earbuds can't report this setting; finish on the value you want.",
                Step("On", .adaptiveVolume(true)), Step("Off", .adaptiveVolume(false))),
            lab(.ancStrengthRaw, "Cancelling strength", hint: "Finish on level 4: a Buds4 Pro capture reported 4.",
                Step("Level 0", .noise(.anc), .ancLevelRaw(0)), Step("Level 4", .noise(.anc), .ancLevelRaw(4))),
            lab(.customPresetIndex, "Custom preset index", hint: "Both send a strong bass curve. Mark which index makes it audible.",
                Step("Index 6", .customEqualizer(bass), .equalizerRaw(6)), Step("Index 7", .customEqualizer(bass), .equalizerRaw(7))),
            lab(.gestures12, "Gestures (12-byte layout)", hint: "Pinch off: a single pinch should stop working.",
                warning: "This layout also sends lighting 0 and quick launch 0, which the app can't read back. Only continue if you can check gestures afterwards.",
                Step("Pinch off", .earbudsControl(pinchOff, lighting: 0, quickLaunch: 0)),
                Step("All on", .earbudsControl(TouchSettings(), lighting: 0, quickLaunch: 0))),
        ]
    }

    /// What the app sends after a test to put back the settings it shows. `nil`: the app doesn't
    /// know the previous value (the earbuds can't report it over LE), so nothing is sent.
    static func restoreCommands(_ kind: Kind, model m: BudsModel, values v: BudsSettings, customBands: [Int],
                                holdModes: (left: Set<NoiseMode>, right: Set<NoiseMode>)) -> [BudsCommand]? {
        let noise = BudsCommand.noise(v.noiseMode ?? .off)
        let equalizer: [BudsCommand] = (m.has(.customEqualizer) ? [.customEqualizer(customBands)] : []) + [.equalizer(v.equalizer)]
        switch kind {
        case .battery, .volume: return []
        case .anc, .ambient, .adaptive: return [noise]
        case .ancLevel: return [.ancLevel(v.ancLevel, levels: m.ancLevels), noise]
        case .ambientLevel: return [.ambientLevel(v.ambientLevel, levels: m.ambientLevels), noise]
        case .voiceDetect: return [.voiceDetect(v.voiceDetect)]
        case .ancOneEarbud: return [.ancOneEarbud(v.ancOneEarbud, padded: m.paddedAncOneEarbud)]
        case .equalizer, .customEqualizer, .customPresetIndex: return equalizer
        case .balance: return [.balance(v.balance)]
        case .sidetone: return [.sidetone(v.sidetone)]
        case .gamingMode: return [.gamingMode(v.gamingMode)]
        case .pauseMedia: return [.pauseMediaOnRemove(v.pauseMediaOnRemove)]
        case .inEarCalls: return [.inEarCalls(v.inEarCalls)]
        case .gestures, .tap, .doubleTap, .tripleTap, .hold, .swipe, .callsDoubleTap, .callsHold, .lighting, .gestures12:
            return [.touch(v.touch, layout: m.touchLayout)]
        case .touchHold: return [.touchHold(left: v.holdLeft, right: v.holdRight)]
        case .touchHoldModes:
            return [.touchHoldNoiseModes(left: holdModes.left, right: holdModes.right), .touchHold(left: v.holdLeft, right: v.holdRight)]
        case .edgeVolume: return [.edgeVolume(v.edgeVolume)]
        case .seamless: return [.seamless(v.seamless)]
        case .neckStretch: return [.neckStretch(v.neckStretch)]
        case .find: return [.find(false)]
        // Samsung: siren detect is off by default.
        case .sirenDetect: return [.sirenDetect(v.sirenDetect ?? false)]
        case .voiceDetectTimeout:
            return [.voiceDetect(v.voiceDetect)] + (v.voiceDetectTimeout.map { [BudsCommand.voiceDetectTimeout($0)] } ?? [])
        case .ambientCustomize: return [.customizeAmbient(v.ambientCustomization ?? AmbientCustomization()), noise]
        case .ancStrengthRaw: return [noise]
        case .adaptiveEqualizer, .adaptiveVolume: return nil
        }
    }
}
