import Foundation

/// A settings message for the buds. IDs follow Samsung's manager plugins and
/// GalaxyBudsClient (`SppMessageEnums.cs`); see docs/PROTOCOL.md.
struct BudsCommand: Equatable {
    let id: UInt8
    let payload: Data
    let name: String

    init(_ id: UInt8, _ payload: [UInt8] = [], _ name: String) {
        self.id = id
        self.payload = Data(payload)
        self.name = name
    }

    var frame: Data { FrameCodec.encode(id: id, payload: payload) }

    // MARK: Message IDs
    enum ID {
        static let ancOneEarbud: UInt8 = 0x6F
        static let inEarPauseMedia: UInt8 = 0x6C
        static let inEarCalls: UInt8 = 0x6E
        static let noiseControls: UInt8 = 0x78
        static let voiceDetect: UInt8 = 0x7A
        static let ancLevel: UInt8 = 0x83
        static let ambientLevel: UInt8 = 0x84
        static let gamingMode: UInt8 = 0x85
        static let equalizer: UInt8 = 0x86
        static let sidetone: UInt8 = 0x8B
        static let balance: UInt8 = 0x8F
        static let lockTouchpad: UInt8 = 0x90
        static let touchHold: UInt8 = 0x92
        static let touchHoldNoiseModes: UInt8 = 0x79
        static let customEqualizer: UInt8 = 0x89
        static let edgeVolume: UInt8 = 0x95
        static let findStart: UInt8 = 0xA0
        static let findStop: UInt8 = 0xA1
        static let seamless: UInt8 = 0xAF
        static let neckStretch: UInt8 = 0xC9
        // Phase 4 (Buds4 Pro). Sources in PROTOCOL_EVIDENCE.md (GalaxyBudsClient @591e724).
        static let customizeAmbient: UInt8 = 0x82
        static let voiceDetectTimeout: UInt8 = 0x7B
        static let adaptiveVolume: UInt8 = 0xD9
        static let adaptiveEqualizer: UInt8 = 0xDA
        static let sirenDetect: UInt8 = 0xDE
    }

    private static func flag(_ on: Bool) -> UInt8 { on ? 1 : 0 }
    private static func clamp(_ v: Int, _ hi: Int) -> UInt8 { UInt8(max(0, min(hi, v))) }

    // MARK: Builders
    static func noise(_ mode: NoiseMode) -> BudsCommand { .init(ID.noiseControls, [mode.rawValue], "Noise mode \(mode.rawValue)") }
    static func ancLevel(_ level: Int, levels: Int) -> BudsCommand { .init(ID.ancLevel, [clamp(level, max(0, levels - 1))], "ANC level") }
    static func ambientLevel(_ level: Int, levels: Int) -> BudsCommand { .init(ID.ambientLevel, [clamp(level, max(0, levels - 1))], "Ambient level") }
    static func voiceDetect(_ on: Bool) -> BudsCommand { .init(ID.voiceDetect, [flag(on)], "Voice detect") }
    static func ancOneEarbud(_ on: Bool, padded: Bool) -> BudsCommand {
        .init(ID.ancOneEarbud, padded ? [0, 0, flag(on)] : [flag(on)], "ANC with one earbud")
    }
    static func equalizer(_ preset: Int) -> BudsCommand { .init(ID.equalizer, [clamp(preset, customPreset)], "Equalizer") }

    /// Preset index Samsung uses for the custom curve.
    static let customPreset = 6
    static let customBands = ["63", "125", "250", "500", "1k", "2k", "4k", "8k", "16k"]
    /// Custom equalizer (Buds3 / Buds3 Pro plugin): `[9, band1 … band9]`,
    /// each band −10…+10 as a signed byte, lowest frequency first.
    static func customEqualizer(_ bands: [Int]) -> BudsCommand {
        let values = (0..<customBands.count).map { i -> UInt8 in
            let v = i < bands.count ? max(-10, min(10, bands[i])) : 0
            return UInt8(bitPattern: Int8(v))
        }
        return .init(ID.customEqualizer, [UInt8(customBands.count)] + values, "Custom equalizer")
    }
    static func balance(_ value: Int) -> BudsCommand { .init(ID.balance, [clamp(value, 32)], "Balance") }
    static func sidetone(_ on: Bool) -> BudsCommand { .init(ID.sidetone, [flag(on)], "Sidetone") }
    static func gamingMode(_ on: Bool) -> BudsCommand { .init(ID.gamingMode, [flag(on)], "Game mode") }
    static func pauseMediaOnRemove(_ on: Bool) -> BudsCommand { .init(ID.inEarPauseMedia, [flag(on)], "Pause on removal") }
    /// The buds store "disabled", hence the inversion.
    static func inEarCalls(_ on: Bool) -> BudsCommand { .init(ID.inEarCalls, [flag(!on)], "Calls on insertion") }
    static func seamless(_ on: Bool) -> BudsCommand { .init(ID.seamless, [flag(!on)], "Seamless switching") }
    static func neckStretch(_ on: Bool) -> BudsCommand { .init(ID.neckStretch, [flag(on)], "Neck reminder") }
    static func edgeVolume(_ on: Bool) -> BudsCommand { .init(ID.edgeVolume, [flag(on)], "Edge volume") }
    static func touchHold(left: Int, right: Int) -> BudsCommand { .init(ID.touchHold, [UInt8(left), UInt8(right)], "Touch and hold") }

    /// Which noise modes pinch-and-hold cycles through, per earbud (Samsung
    /// "Switch noise controls"): bit 0x08 ANC, 0x04 off, 0x02 adaptive, 0x01 ambient.
    static func noiseModeMask(_ modes: Set<NoiseMode>) -> UInt8 {
        var mask: UInt8 = 0
        if modes.contains(.anc) { mask |= 0x08 }
        if modes.contains(.off) { mask |= 0x04 }
        if modes.contains(.adaptive) { mask |= 0x02 }
        if modes.contains(.ambient) { mask |= 0x01 }
        return mask
    }
    static func touchHoldNoiseModes(left: Set<NoiseMode>, right: Set<NoiseMode>) -> BudsCommand {
        .init(ID.touchHoldNoiseModes, [noiseModeMask(left), noiseModeMask(right)], "Touch and hold noise modes")
    }
    // MARK: Phase 4 — Buds4 Pro (experimental until confirmed by ear; see PROTOCOL_EVIDENCE.md)

    /// UASC_SIREN_DETECT: `[on]`.
    static func sirenDetect(_ on: Bool) -> BudsCommand { .init(ID.sirenDetect, [flag(on)], "Siren detect") }
    /// SET_DETECT_CONVERSATIONS_DURATION: `[0]` 5 s, `[1]` 10 s, `[2]` 15 s.
    static func voiceDetectTimeout(_ t: VoiceDetectTimeout) -> BudsCommand {
        .init(ID.voiceDetectTimeout, [t.rawValue], "Voice detect timeout")
    }
    /// CUSTOMIZE_AMBIENT_SOUND: `[on, left 0…2, right 0…2, tone 0…4]`, clamped.
    static func customizeAmbient(_ a: AmbientCustomization) -> BudsCommand {
        .init(ID.customizeAmbient,
              [flag(a.enabled), clamp(a.left, AmbientCustomization.maxSide), clamp(a.right, AmbientCustomization.maxSide),
               clamp(a.tone, AmbientCustomization.maxTone)], "Customize ambient")
    }
    /// ADAPTIVE_EQ_CONTROL: `[on]` (lab only).
    static func adaptiveEqualizer(_ on: Bool) -> BudsCommand { .init(ID.adaptiveEqualizer, [flag(on)], "Adaptive EQ") }
    /// ADAPTIVE_EQ_VOLUME_CONTROL: `[on]` (lab only; GalaxyBudsClient's "adaptive volume").
    static func adaptiveVolume(_ on: Bool) -> BudsCommand { .init(ID.adaptiveVolume, [flag(on)], "Adaptive volume") }
    /// Selects the custom curve with an explicit preset byte (lab: Pinna uses 6, GalaxyBudsClient 7).
    static func equalizerRaw(_ value: UInt8) -> BudsCommand { .init(ID.equalizer, [value], "Equalizer \(value)") }
    /// NOISE_REDUCTION_LEVEL with a raw level (lab only). Buds3 Pro uses 0…4 and a Buds4 Pro status
    /// capture reports 4, but the Buds4 Pro range is unconfirmed, so values are limited to 0…4.
    static func ancLevelRaw(_ level: UInt8) -> BudsCommand { .init(ID.ancLevel, [min(level, 4)], "ANC level \(min(level, 4))") }

    /// Buds4-generation LOCK_TOUCHPAD, 12 bytes (GalaxyBudsClient `LockTouchpadEncoder`):
    /// `[0 reserved, 1 master, single, double, triple, hold, call double, call hold, swipe,
    /// call double (duplicate), lighting, quick launch]`. Lighting and quick launch are bytes
    /// the official app echoes from the earbuds' status, which Pinna cannot read over LE, so
    /// they are explicit parameters: **lab only** until confirmed.
    static func earbudsControl(_ t: TouchSettings, lighting: UInt8, quickLaunch: UInt8) -> BudsCommand {
        let call = flag(t.callsDoubleTap)
        return .init(ID.lockTouchpad, [0, 1, flag(t.tap), flag(t.doubleTap), flag(t.tripleTap), flag(t.hold), call,
                                       flag(t.callsHold), flag(t.swipe), call, lighting, quickLaunch],
                     "Gestures (Buds4 layout)")
    }

    static func find(_ start: Bool) -> BudsCommand { .init(start ? ID.findStart : ID.findStop, [], start ? "Find start" : "Find stop") }

    static func touch(_ t: TouchSettings, layout: TouchLockLayout) -> BudsCommand {
        let gestures = [t.tap, t.doubleTap, t.tripleTap, t.hold].map(flag)
        let payload: [UInt8]
        switch layout {
        case .single:
            payload = [flag(!t.enabled)]
        case .advanced:
            payload = [flag(t.enabled)] + gestures + [flag(t.callsDoubleTap), flag(t.callsHold)]
        case .advancedLighting:
            // Over LE, 10-byte messages with byte 0 (master) = 0 had no effect in the 1.10.2 test, so it stays 1
            // and "off" clears pinches and swipe, like Samsung's "Media controls". Hold is always 1 there too.
            let on = { (v: Bool) in flag(t.enabled && v) }
            payload = [1, on(t.tap), on(t.doubleTap), on(t.tripleTap), 1, flag(t.callsDoubleTap), flag(t.callsHold), on(t.swipe),
                       UInt8(max(1, min(3, t.lighting))), 0]
        }
        return .init(ID.lockTouchpad, payload, "Gestures")
    }
}

/// Touch/gesture configuration sent as one LOCK_TOUCHPAD message.
struct TouchSettings: Codable, Equatable {
    var enabled = true
    var tap = true
    var doubleTap = true
    var tripleTap = true
    var hold = true
    var callsDoubleTap = true
    var callsHold = true
    var swipe = true
    /// 1 steady, 2 solid, 3 breathing (Buds3 Pro plugin).
    var lighting = 1
}

/// Voice detect: how long after you stop talking the earbuds return to the previous mode.
enum VoiceDetectTimeout: UInt8, CaseIterable, Codable, Identifiable {
    case seconds5 = 0, seconds10 = 1, seconds15 = 2
    var id: UInt8 { rawValue }
    var seconds: Int { [5, 10, 15][Int(rawValue)] }
}

/// Customize ambient sound: per-side amplification and tone (CUSTOMIZE_AMBIENT_SOUND, 0x82).
struct AmbientCustomization: Codable, Equatable {
    /// Ranges from GalaxyBudsClient's ambient page for models without "extra loud" ambient.
    static let maxSide = 2
    static let maxTone = 4
    var enabled = false
    var left = 1
    var right = 1
    var tone = 2
}
