import Foundation

/// Last values *sent* to the buds, per model: the user's **requested** settings. The buds never
/// report their state over BLE, so this is the only state the app can show; it is not verified
/// hardware state (see `LabResult` for what the developer confirmed by ear).
///
/// Stored as JSON per model (`pinna.settings.<model id>`). Fields added after 1.12.1 are
/// optional so that settings saved by older versions still decode (synthesized `Codable` does
/// not apply default values to missing keys); `nil` means "never set from this app".
struct BudsSettings: Codable, Equatable {
    var noiseMode: NoiseMode?
    var ancLevel = 2
    var ambientLevel = 1
    var voiceDetect = false
    var ancOneEarbud = false
    var equalizer = 0
    /// Custom equalizer curve, 9 bands −10…+10; nil = flat.
    var customEqualizer: [Int]?
    var balance = 16
    var sidetone = false
    var gamingMode = false
    var pauseMediaOnRemove = true
    var inEarCalls = true
    var seamless = true
    var neckStretch = false
    var edgeVolume = false
    var holdLeft = 2
    var holdRight = 2
    /// Noise modes pinch-and-hold switches between; nil = default (ANC, ambient).
    var holdModesLeft: Set<NoiseMode>?
    var holdModesRight: Set<NoiseMode>?
    var touch = TouchSettings()

    // Phase 4 (optional: absent in settings saved by 1.12.1 and Phase 3)
    var sirenDetect: Bool?
    var voiceDetectTimeout: VoiceDetectTimeout?
    var ambientCustomization: AmbientCustomization?
}
