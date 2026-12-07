import Foundation

/// Which message IDs Pinna may write to the earbuds at all.
///
/// Every frame goes through `BudsController.send`, which refuses an ID that is not listed
/// here. The list holds only *settings* messages with a known payload (PROTOCOL_EVIDENCE.md).
/// Firmware update, reset, factory/debug, battery calibration and earbud→host status IDs are
/// deliberately absent, so neither the app nor the hardware lab can send them, even by mistake.
enum CommandSafety {
    typealias ID = BudsCommand.ID

    /// Settings IDs used by Pinna 1.12.1 (all models).
    static let established: Set<UInt8> = [
        ID.noiseControls, ID.ancLevel, ID.ambientLevel, ID.ancOneEarbud, ID.voiceDetect,
        ID.equalizer, ID.customEqualizer, ID.balance, ID.sidetone, ID.gamingMode,
        ID.inEarPauseMedia, ID.inEarCalls, ID.lockTouchpad, ID.touchHold, ID.touchHoldNoiseModes,
        ID.edgeVolume, ID.findStart, ID.findStop, ID.seamless, ID.neckStretch,
    ]

    /// Added in Phase 4 from GalaxyBudsClient evidence; experimental on Buds4 Pro.
    static let experimental: Set<UInt8> = [
        ID.sirenDetect, ID.voiceDetectTimeout, ID.customizeAmbient, ID.adaptiveEqualizer, ID.adaptiveVolume,
    ]

    static var allowed: Set<UInt8> { established.union(experimental) }

    /// Never sent: reset, firmware update (FOTA), factory/debug modes, battery calibration
    /// reset, and status messages that only the earbuds send. Kept as a list so a test can
    /// prove none of them is ever allowed.
    static let forbidden: Set<UInt8> = Set([0x50, 0x60, 0x61, 0xCF] + Array(0x15...0x17) + Array(0x20...0x2A) + Array(0xB0...0xBE))

    static func isAllowed(_ id: UInt8) -> Bool { allowed.contains(id) && !forbidden.contains(id) }
    static func isAllowed(_ command: BudsCommand) -> Bool { isAllowed(command.id) }
}
