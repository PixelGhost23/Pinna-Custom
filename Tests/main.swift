import Foundation

func data(_ s: String) -> Data { Data(s.split(separator: " ").map { UInt8($0, radix: 16)! }) }
func hex(_ d: Data) -> String { d.map { String(format: "%02X", $0) }.joined(separator: " ") }

// Real 39-byte merged advertisement + scan response from the inspected Buds3 Pro.
let frame = data("75 00 42 09 81 02 14 15 03 21 01 08 A2 0C 01 54 06 3C 00 00 00 00 00 00 00 00 00 5A 1E 77 C3 08 00 2C 58 58 00 03 14")
let token = data("5A 1E 77 C3 08 00")

precondition(frame.count == 39)
precondition(AdvertisementDecoder.isBudsFrame(frame))
precondition(AdvertisementDecoder.learnedToken(from: frame) == token)

let full = AdvertisementDecoder.decode(frame)!
precondition(full.caseLevel == 44 && full.a == 88 && full.b == 88)
precondition(full.status == 0x00)
precondition(full.suffix == [0x00, 0x03, 0x14])
precondition(full.token == token)
precondition(full.batteryCount == 3 && !full.partial && full.hasBatteryValues)
precondition(full.validBatteryCount == 3)
precondition(full.rawValues == [44, 88, 88])

// Bit-7 charging is an unverified diagnostics candidate only.
precondition(AdvertisementDecoder.chargingCandidate(0x2C) == nil)
precondition(AdvertisementDecoder.chargingCandidate(0xFF) == nil)
precondition(AdvertisementDecoder.chargingCandidate(0x80) == 0)
precondition(AdvertisementDecoder.chargingCandidate(0xE4) == 100)
precondition(AdvertisementDecoder.chargingCandidate(0xE5) == nil)

// Each percentage is independently optional; >100 is "unavailable", not a flag.
for index in [33, 34, 35] {
    var b = [UInt8](frame); b[index] = 255
    let p = AdvertisementDecoder.decode(Data(b))!
    let values = [p.caseLevel, p.a, p.b]
    precondition(values[index - 33] == nil)
    precondition(p.validBatteryCount == 2)
    for other in 0..<3 where other != index - 33 { precondition(values[other] != nil) }
}

var b = [UInt8](frame)
b[33] = 255; b[35] = 255
let leftOnly = AdvertisementDecoder.decode(Data(b))!
precondition(leftOnly.caseLevel == nil && leftOnly.a == 88 && leftOnly.b == nil)
b[34] = 0
precondition(AdvertisementDecoder.decode(Data(b))?.a == 0)
b[34] = 255
let none = AdvertisementDecoder.decode(Data(b))!
precondition(none.a == nil && none.b == nil && none.caseLevel == nil && !none.hasBatteryValues)
precondition(none.validBatteryCount == 0)

// A raw byte of 0x80|percent stays "unavailable" for the real values and only
// shows up as a charging candidate in diagnostics.
var charging = [UInt8](frame)
charging[34] = 0xE4
let candidateFrame = AdvertisementDecoder.decode(Data(charging))!
precondition(candidateFrame.a == nil && candidateFrame.validBatteryCount == 2)
precondition(candidateFrame.rawValues == [44, 0xE4, 88])
precondition(AdvertisementDecoder.chargingCandidate(candidateFrame.rawValues[1]) == 100)

// Advertising-only frame: still recognised as Buds, but no battery block.
let advertisingOnly = Data(frame.prefix(26))
precondition(AdvertisementDecoder.isBudsFrame(advertisingOnly))
precondition(AdvertisementDecoder.decode(advertisingOnly) == nil)
precondition(AdvertisementDecoder.learnedToken(from: advertisingOnly) == nil)

// Learned identity finds the same block when the blob is shifted or reordered.
let shifted = Data(frame.prefix(26)) + Data([0xAA, 0xBB]) + Data(frame[26...])
precondition(shifted.count == 41)
let shiftedDecoded = AdvertisementDecoder.decode(shifted, tokens: [token])!
precondition(shiftedDecoded.caseLevel == 44 && shiftedDecoded.a == 88 && shiftedDecoded.b == 88)
precondition(shiftedDecoded.frameLength == 41 && shiftedDecoded.batteryCount == 3)
precondition(AdvertisementDecoder.decode(shifted) == nil)

// A coincidental token match in the advertising tail must not hide the real
// block near the end of the blob.
let earlyToken = Data(frame.prefix(15)) + token + Data(frame[21...])
precondition(earlyToken.count == 39)
let earlyDecoded = AdvertisementDecoder.decode(earlyToken, tokens: [token])!
precondition(earlyDecoded.caseLevel == 44 && earlyDecoded.a == 88 && earlyDecoded.b == 88)
precondition(earlyDecoded.batteryCount == 3)

// Bootstrapping without a learned token: a shortened scan response keeps the
// block at the observed offset and still decodes the values it carries.
let oneValueFrame = Data(frame.prefix(26)) + data("00") + token + data("2C") + data("00 03 14")
precondition(oneValueFrame.count == 37)
let oneValue = AdvertisementDecoder.decode(oneValueFrame)!
precondition(oneValue.caseLevel == 44 && oneValue.a == nil && oneValue.b == nil)
precondition(oneValue.batteryCount == 1 && oneValue.partial && oneValue.token == token)

let twoValueFrame = Data(frame.prefix(26)) + data("00") + token + data("2C 58") + data("00 03 14")
precondition(twoValueFrame.count == 38)
let twoValues = AdvertisementDecoder.decode(twoValueFrame)!
precondition(twoValues.caseLevel == 44 && twoValues.a == 88 && twoValues.b == nil)
precondition(twoValues.batteryCount == 2 && twoValues.partial && twoValues.token == token)

// A learned identity also wins when the trailing bytes are not the known
// 00 03 14 suffix; the decoder must not drop the frame because of it.
let otherSuffix = Data(frame.prefix(26)) + data("00") + token + data("2C 58 58") + data("01 07 22")
let tolerant = AdvertisementDecoder.decode(otherSuffix, tokens: [token])!
precondition(tolerant.caseLevel == 44 && tolerant.a == 88 && tolerant.b == 88)
precondition(tolerant.suffix == [0x01, 0x07, 0x22])
precondition(AdvertisementDecoder.decode(otherSuffix) == nil)

// Without a learned identity only the canonical block positions are accepted.
for n in 0..<frame.count { precondition(AdvertisementDecoder.decode(Data(frame.prefix(n))) == nil) }
b = [UInt8](frame); b[36] = 1
precondition(AdvertisementDecoder.decode(Data(b)) == nil)
precondition(AdvertisementDecoder.decode(frame + Data([0])) == nil)
precondition(AdvertisementDecoder.decode(data("75 00 42 09 81 02 14 15 03 21 02 08 A2 0C 01 54 06 3C 00 00 00 00 00 00 00 00 00 5A 1E 77 C3 08 00 2C 58 58 00 03 14")) == nil)
precondition(!AdvertisementDecoder.isBudsFrame(data("4C 00 42 09 81 02 14 15 03 21 01")))
precondition(!AdvertisementDecoder.isBudsFrame(Data()))

// MARK: - Header variants (Buds4 Pro investigation)

// The Buds3 Pro capture is the verified header.
precondition(AdvertisementDecoder.headerMatch(frame) == .verified)
// Reported on Galaxy Buds4 Pro: `42 09 81 02 14 15 06 21 01`. Only the header bytes
// are from that report; the rest of this frame is the Buds3 Pro capture (synthetic).
var variantBytes = [UInt8](frame); variantBytes[8] = 0x06
let variantFrame = Data(variantBytes)
precondition(AdvertisementDecoder.headerMatch(variantFrame) == .variant(0x06))
// The unverified header is not decoded for the displayed battery: no invented values.
precondition(!AdvertisementDecoder.isBudsFrame(variantFrame))
precondition(AdvertisementDecoder.decode(variantFrame) == nil)
precondition(AdvertisementDecoder.decode(variantFrame, tokens: [token]) == nil)
precondition(AdvertisementDecoder.modelColorID(variantFrame) == nil)
// Diagnostics-only preview applies the Buds3 Pro layout so a capture can be checked.
let preview = AdvertisementDecoder.unverifiedVariantPreview(variantFrame)!
precondition(preview.caseLevel == 44 && preview.a == 88 && preview.b == 88)
precondition(AdvertisementDecoder.unverifiedVariantPreview(frame) == nil)   // verified frames get no preview
// Any other differing byte is not the variant.
var otherHeader = [UInt8](frame); otherHeader[5] = 0x00
precondition(AdvertisementDecoder.headerMatch(Data(otherHeader)) == .otherSamsung)
var twoDiffs = variantBytes; twoDiffs[10] = 0x02
precondition(AdvertisementDecoder.headerMatch(Data(twoDiffs)) == .otherSamsung)
precondition(AdvertisementDecoder.headerMatch(data("75 00 42")) == .otherSamsung)
precondition(AdvertisementDecoder.headerMatch(data("4C 00 42 09 81 02 14 15 03 21 01")) == .notSamsung)
precondition(AdvertisementDecoder.headerMatch(Data()) == .notSamsung)

// MARK: - Advertisement gate (same decisions as 1.12.1, with reasons)

func gate(_ d: Data?, selected: Bool = true, learned: Data? = nil, rssi: Int = -50) -> AdvertisementGate.Verdict {
    AdvertisementGate.evaluate(manufacturer: d, hasSelection: selected, learnedToken: learned, rssi: rssi)
}
let otherToken = data("01 02 03 04 05 06")
// Accepted with the learned token, nothing new to learn.
var v = gate(frame, learned: token)
precondition(v.rejection == nil && v.accepted?.a == 88 && v.learnToken == nil)
// First strong frame teaches the token, exactly at the old -75 dBm threshold.
v = gate(frame, rssi: -74)
precondition(v.rejection == nil && v.learnToken == token)
v = gate(frame, rssi: -75)
precondition(v.accepted == nil && v.rejection == .weakSignalBeforeTokenLearned && v.decoded?.a == 88)
// Another pair's block (different token) is refused once a token is learned.
v = gate(frame, learned: otherToken)
precondition(v.accepted == nil && v.rejection == .tokenMismatch)
precondition(gate(frame, selected: false).rejection == .noSelectedEarbuds)
precondition(gate(nil).rejection == .noManufacturerData)
precondition(gate(data("4C 00 02 15")).rejection == .notSamsung)
precondition(gate(Data(otherHeader)).rejection == .otherSamsungHeader)
precondition(gate(variantFrame, learned: token).rejection == .unverifiedHeaderVariant)
precondition(gate(variantFrame, learned: token).accepted == nil)
precondition(gate(advertisingOnly).rejection == .noBatteryBlock)
var allUnavailable = [UInt8](frame); allUnavailable[33] = 255; allUnavailable[34] = 255; allUnavailable[35] = 255
precondition(gate(Data(allUnavailable), learned: token).rejection == .noValidBatteryValues)
// Parity with the 1.12.1 inline logic on every single-byte change of the capture.
for i in 0..<frame.count {
    for value: UInt8 in [0x00, 0x06, 0x64, 0xFF] {
        var m = [UInt8](frame); m[i] = value
        let d = Data(m)
        for learned in [nil, token] {
            for rssi in [-50, -90] {
                // 1.12.1: guard isBudsFrame, decode, hasBatteryValues; learn if rssi > -75; token check.
                var legacyToken = learned
                var legacyAccepted = false
                if AdvertisementDecoder.isBudsFrame(d),
                   let dec = AdvertisementDecoder.decode(d, tokens: learned.map { [$0] } ?? []), dec.hasBatteryValues {
                    if legacyToken == nil, let t = dec.token, rssi > -75 { legacyToken = t }
                    legacyAccepted = dec.token == nil || dec.token == legacyToken
                }
                let g = gate(d, learned: learned, rssi: rssi)
                precondition((g.accepted != nil) == legacyAccepted, "gate parity at byte \(i) = \(value)")
                precondition((g.accepted != nil) == (g.rejection == nil))
            }
        }
    }
}

// MARK: - Bluetooth LE diagnostics

let t1 = Date(timeIntervalSince1970: 1_767_225_600.5)   // 2026-01-01T00:00:00.500Z (exact in binary)
let budsID = UUID(uuidString: "00000000-0000-0000-0000-0000000000B4")!
var diag = BLEDiagnostics()
for n in 0..<3 {
    diag.recordAdvertisement(peripheral: budsID, name: "Buds4 Pro", rssi: -50 - n, connectable: true, manufacturer: variantFrame,
                             serviceData: [:], serviceUUIDs: [], verdict: gate(variantFrame, learned: token), learnedToken: token,
                             now: t1 + Double(n))
}
diag.recordAdvertisement(peripheral: budsID, name: "Buds4 Pro", rssi: -50, connectable: true, manufacturer: frame,
                         serviceData: ["A7A473E9-19C6-491B-AEA6-7EA92B8F043A": data("01 54")], serviceUUIDs: ["184E"],
                         verdict: gate(frame, learned: token), learnedToken: token, now: t1)
precondition(diag.advertisements.count == 2)                               // repeats are counted, not stored
precondition(diag.advertisements[0].count == 3 && diag.advertisements[0].rssi == -52)
precondition(diag.advertisements[0].lastSeen == t1 + 2 && diag.advertisements[0].firstSeen == t1)
precondition(diag.advertisements[0].verdict == "unverifiedHeaderVariant" && diag.advertisements[0].header == "variant 06")
precondition(diag.advertisements[0].decoded == nil && diag.advertisements[0].unverifiedPreview?.a == 88)
precondition(diag.advertisements[1].verdict == "accepted" && diag.advertisements[1].unverifiedPreview == nil)
precondition(diag.advertisements[1].decoded?.rawValuesHex == "2C 58 58" && diag.advertisements[1].decoded?.tokenHex == "5A 1E 77 C3 08 00")
precondition(diag.advertisements[0].manufacturerHex.hasPrefix("75 00 42 09 81 02 14 15 06 21 01"))

// 2904 Presentation Format: uint8, exp 0, unit % (0x27AD), namespace SIG, description.
let left2904 = BLEDiagnostics.presentationFormat(data("04 00 AD 27 01 0D 01"))!
precondition(left2904.namespace == 0x01 && left2904.description == BatteryMerge.left)
precondition(BLEDiagnostics.presentationFormat(data("04 00 AD 27 01 0D")) == nil)
precondition(BLEDiagnostics.roleName(0x010D) == "left" && BLEDiagnostics.roleName(0x010E) == "right")
precondition(BLEDiagnostics.roleName(0x0110) == "case" && BLEDiagnostics.roleName(nil) == "unlabelled")
precondition(BLEDiagnostics.roleName(0x0111) == "unmapped 0x0111")

diag.record(.presentationFormat, peripheral: budsID, name: "Buds4 Pro", instance: "180F#0", role: "left",
            bytes: data("04 00 AD 27 01 0D 01"), now: t1)
diag.record(.batteryValue, peripheral: budsID, name: "Buds4 Pro", instance: "180F#0", role: "left",
            bytes: data("57"), detail: "applied", now: t1)
let json = diag.json(context: BLEDiagnostics.Context(app: "Pinna test", model: "Galaxy Buds4 Pro", modelNumber: "SM-R640",
                                                     firmware: nil, learnedTokenHex: "5A 1E 77 C3 08 00",
                                                     knownIdentities: [budsID.uuidString], currentPeripheral: budsID.uuidString),
                     now: t1)
for needle in ["\"format\" : \"pinna-ble-diagnostics/1\"", "\"generatedAt\" : \"2026-01-01T00:00:00.500Z\"",
               "\"verdict\" : \"unverifiedHeaderVariant\"", "\"unverifiedPreview\"", "\"role\" : \"left\"",
               "\"hex\" : \"04 00 AD 27 01 0D 01\"", "\"kind\" : \"batteryValue\"", "\"modelNumber\" : \"SM-R640\""] {
    precondition(json.contains(needle), "diagnostics JSON is missing \(needle)")
}
let parsed = try! JSONSerialization.jsonObject(with: Data(json.utf8)) as! [String: Any]
precondition((parsed["advertisements"] as! [Any]).count == 2 && (parsed["events"] as! [Any]).count == 2)

// Bounded memory: events are a ring, distinct advertisements are capped.
var bounded = BLEDiagnostics()
for n in 0..<(BLEDiagnostics.maxEvents + 5) { bounded.record(.batteryValue, peripheral: budsID, name: nil, detail: "\(n)") }
precondition(bounded.events.count == BLEDiagnostics.maxEvents && bounded.events.first?.detail == "5")
for n in 0..<(BLEDiagnostics.maxAdvertisements + 2) {
    var m = [UInt8](frame); m[20] = UInt8(n % 256); m[21] = UInt8(n / 256)
    bounded.recordAdvertisement(peripheral: budsID, name: nil, rssi: -50, connectable: nil, manufacturer: Data(m),
                                serviceData: [:], serviceUUIDs: [], verdict: gate(Data(m)), learnedToken: nil)
}
precondition(bounded.advertisements.count == BLEDiagnostics.maxAdvertisements && bounded.droppedAdvertisements == 2)

// MARK: - Galaxy Buds4 Pro `06` header (experimental support)

// Sanitized fixture from SM-R640 fw R640XXU0AZD2 captures: real structure and battery
// bytes (case 0x45 = 69, left? 0x50 = 80, right 0x64 = 100), synthetic token AA BB CC DD EE 01.
let b4Hex = "75 00 42 09 81 02 14 15 06 21 01 08 17 0C 01 67 06 3C 00 00 00 00 00 00 00 00 00 AA BB CC DD EE 01 45 50 64 00 05 04"
let b4 = data(b4Hex)
let b4Token = data("AA BB CC DD EE 01")
func b4With(_ values: String) -> Data { data(b4Hex.replacingOccurrences(of: "01 45 50 64 00", with: "01 \(values) 00")) }
precondition(b4.count == 39)
precondition(AdvertisementDecoder.headerMatch(b4) == .buds4ProExperimental)
precondition(!AdvertisementDecoder.isBudsFrame(b4))                      // `isBudsFrame` stays "verified 03"
precondition(AdvertisementDecoder.modelColorID(b4) == 359 && BudsModel.detect(colorID: 359).id == "buds4pro")
let b4Decoded = AdvertisementDecoder.decode(b4)!
precondition(b4Decoded.caseLevel == 69 && b4Decoded.a == 80 && b4Decoded.b == 100)
precondition(b4Decoded.experimental && !full.experimental)
precondition(b4Decoded.token == b4Token && b4Decoded.status == 0x00 && b4Decoded.suffix == [0x00, 0x05, 0x04])
precondition(b4Decoded.rawValues == [0x45, 0x50, 0x64] && b4Decoded.validBatteryCount == 3)
precondition(AdvertisementDecoder.decode(b4, tokens: [b4Token])?.a == 80)
precondition(AdvertisementDecoder.unverifiedVariantPreview(b4) == nil)    // supported now: no "preview"
// Observed battery regions, each channel independent.
precondition(AdvertisementDecoder.decode(b4With("45 51 64"))!.a == 81)
let rightGone = AdvertisementDecoder.decode(b4With("45 52 65"))!         // 0x65 = 101: unavailable
precondition(rightGone.caseLevel == 69 && rightGone.a == 82 && rightGone.b == nil && rightGone.validBatteryCount == 2)
let caseGone = AdvertisementDecoder.decode(b4With("65 50 64"))!
precondition(caseGone.caseLevel == nil && caseGone.a == 80 && caseGone.b == 100)
let ffLeft = AdvertisementDecoder.decode(b4With("45 FF 64"))!            // 255: unavailable, not clamped
precondition(ffLeft.a == nil && ffLeft.caseLevel == 69 && ffLeft.b == 100 && ffLeft.rawValues == [0x45, 0xFF, 0x64])
precondition(AdvertisementDecoder.decode(b4With("00 64 00"))!.caseLevel == 0)   // 0 and 100 are valid
precondition(!AdvertisementDecoder.decode(b4With("65 FF 65"))!.hasBatteryValues)
// Advertising-only (26 bytes): recognised, no battery block.
let b4AdvOnly = Data(b4.prefix(26))
precondition(AdvertisementDecoder.headerMatch(b4AdvOnly) == .buds4ProExperimental)
precondition(AdvertisementDecoder.decode(b4AdvOnly) == nil && AdvertisementDecoder.decode(b4AdvOnly, tokens: [b4Token]) == nil)
// Only the captured layout: exactly 39 bytes, block at 26, suffix starting with 00.
for n in 0..<39 { precondition(AdvertisementDecoder.decode(Data(b4.prefix(n)), tokens: [b4Token]) == nil) }
precondition(AdvertisementDecoder.decode(b4 + Data([0]), tokens: [b4Token]) == nil)
var b4BadSuffix = [UInt8](b4); b4BadSuffix[36] = 0x01
precondition(AdvertisementDecoder.decode(Data(b4BadSuffix), tokens: [b4Token]) == nil)
let b4Shifted = Data(b4.prefix(26)) + Data([0xAA, 0xBB]) + Data(b4[26...])
precondition(AdvertisementDecoder.decode(b4Shifted, tokens: [b4Token]) == nil)   // no token search for 06
// Unsupported variants stay diagnostics-only.
var b4OtherColor = [UInt8](b4); b4OtherColor[15] = 0x54                  // 06 with the Buds3 Pro colour ID 340
precondition(AdvertisementDecoder.headerMatch(Data(b4OtherColor)) == .variant(0x06))
precondition(AdvertisementDecoder.decode(Data(b4OtherColor)) == nil)
var b4Buds4 = [UInt8](b4); b4Buds4[15] = 0x63                            // 06 with Galaxy Buds4 (non-Pro) 355
precondition(AdvertisementDecoder.headerMatch(Data(b4Buds4)) == .variant(0x06))
for other: UInt8 in [0x00, 0x04, 0x05, 0x07, 0xFF] {
    var m = [UInt8](b4); m[8] = other
    precondition(AdvertisementDecoder.headerMatch(Data(m)) == .variant(other))
    precondition(AdvertisementDecoder.decode(Data(m)) == nil)
    precondition(gate(Data(m), learned: b4Token).rejection == .unverifiedHeaderVariant)
}
// Gate: tokens, signal, model.
func gate4(_ d: Data, learned: Data? = nil, rssi: Int = -50, model: String? = "buds4pro") -> AdvertisementGate.Verdict {
    AdvertisementGate.evaluate(manufacturer: d, hasSelection: true, learnedToken: learned, rssi: rssi, selectedModelID: model)
}
precondition(gate4(b4, learned: b4Token).accepted?.b == 100 && gate4(b4, learned: b4Token).learnToken == nil)
precondition(gate4(b4, learned: otherToken).rejection == .tokenMismatch)          // someone else's Buds4 Pro
precondition(gate4(b4).learnToken == b4Token)                                       // strong signal, right model
precondition(gate4(b4, rssi: -80).rejection == .weakSignalBeforeTokenLearned)     // weak: association decides
precondition(gate4(b4, rssi: -80).decoded?.token == b4Token)
precondition(gate4(b4, model: "buds3pro").rejection == .modelMismatchBeforeTokenLearned)
precondition(gate4(frame, model: "buds4pro").rejection == .modelMismatchBeforeTokenLearned)  // nearby Buds3 Pro
precondition(gate4(b4, learned: b4Token, model: "buds3pro").accepted != nil)        // learned token is the identity
precondition(gate4(b4, model: "unknown").learnToken == b4Token && gate4(b4, model: nil).learnToken == b4Token)
precondition(gate4(b4AdvOnly, learned: b4Token).rejection == .noBatteryBlock)
precondition(gate4(b4With("65 FF 65"), learned: b4Token).rejection == .noValidBatteryValues)
precondition(gate4(b4With("45 52 65"), learned: b4Token).accepted?.b == nil)       // partial frame still applies
precondition(gate4(b4With("45 52 65"), learned: b4Token).accepted?.a == 82)
// Backward compatibility: the Buds3 Pro path is unchanged with a matching or unknown model.
precondition(gate4(frame, model: "buds3pro").learnToken == token && gate4(frame, learned: token, model: "buds3pro").accepted?.a == 88)
precondition(AdvertisementGate.modelConsistent(frame, "buds3pro") && AdvertisementGate.modelConsistent(b4, "buds4pro"))
precondition(!AdvertisementGate.modelConsistent(b4, "buds3pro") && AdvertisementGate.modelConsistent(advertisingOnly, nil))
// Diagnostics label.
precondition(BLEDiagnostics.describe(.buds4ProExperimental) == "buds4pro 06 (experimental)")

// MARK: - Battery merge: independent channels, fresh vs last-known

let f0 = Date(timeIntervalSince1970: 1_800_000_000)
var m4 = BatteryMerge()
m4.setRaw(.adv, BatteryMerge.caseRole, 0x45, now: f0)
m4.setRaw(.adv, BatteryMerge.left, 0x50, now: f0)
m4.setRaw(.adv, BatteryMerge.right, 0x64, now: f0)
precondition(m4.value(BatteryMerge.caseRole) == 69 && m4.value(BatteryMerge.left) == 80 && m4.value(BatteryMerge.right) == 100)
precondition(m4.reading(BatteryMerge.left, now: f0 + 60)!.isFresh)
precondition(m4.reading(BatteryMerge.left, now: f0 + 60)!.source == .adv)
// Right reported unavailable (0x65): right keeps its last-known value but is no longer fresh; others untouched.
m4.setRaw(.adv, BatteryMerge.right, 0x65, now: f0 + 10)
m4.setRaw(.adv, BatteryMerge.left, 0x52, now: f0 + 10)
m4.setRaw(.adv, BatteryMerge.caseRole, 0x45, now: f0 + 10)
precondition(m4.value(BatteryMerge.right) == 100 && !m4.reading(BatteryMerge.right, now: f0 + 11)!.isFresh)
precondition(m4.value(BatteryMerge.left) == 82 && m4.reading(BatteryMerge.left, now: f0 + 11)!.isFresh)
precondition(m4.reading(BatteryMerge.caseRole, now: f0 + 11)!.changedAt == f0)        // unchanged value keeps its change time
precondition(m4.reading(BatteryMerge.caseRole, now: f0 + 11)!.observedAt == f0 + 10)  // but counts as observed
// 101 and 255 are never stored or clamped; nil (absent byte) changes nothing.
m4.setRaw(.adv, BatteryMerge.left, 101, now: f0 + 12)
m4.setRaw(.adv, BatteryMerge.left, 255, now: f0 + 12)
m4.setRaw(.adv, BatteryMerge.left, nil, now: f0 + 12)
precondition(m4.value(BatteryMerge.left) == 82 && !m4.reading(BatteryMerge.left, now: f0 + 13)!.isFresh)
// Old readings become last-known after `freshInterval`.
precondition(!m4.reading(BatteryMerge.caseRole, now: f0 + 10 + BatteryMerge.freshInterval + 1)!.isFresh)
precondition(m4.reading(BatteryMerge.caseRole, now: f0 + 10 + BatteryMerge.freshInterval + 1)!.value == 69)
// Display: a value without a fresh role is "last known"; no value is never marked.
precondition(BatteryMerge.isLastKnown(69, role: BatteryMerge.caseRole, fresh: [BatteryMerge.left]))
precondition(!BatteryMerge.isLastKnown(82, role: BatteryMerge.left, fresh: [BatteryMerge.left]))
precondition(!BatteryMerge.isLastKnown(nil, role: BatteryMerge.right, fresh: []))
// GATT stays authoritative where it is current, and a broadcast "unavailable" does not make it stale.
m4.setRaw(.gatt, BatteryMerge.right, 0x64, now: f0 + 20)
precondition(m4.reading(BatteryMerge.right, now: f0 + 21)!.isFresh && m4.value(BatteryMerge.right) == 100)
m4.setRaw(.adv, BatteryMerge.right, 0xFF, now: f0 + 22)
precondition(m4.reading(BatteryMerge.right, now: f0 + 23)!.isFresh && m4.value(BatteryMerge.right) == 100)
// ...without blocking a newer broadcast change.
m4.setRaw(.gatt, BatteryMerge.caseRole, 0x45, now: f0 + 30)
m4.setRaw(.adv, BatteryMerge.caseRole, 0x46, now: f0 + 40)
precondition(m4.value(BatteryMerge.caseRole) == 70 && m4.reading(BatteryMerge.caseRole, now: f0 + 41)!.source == .adv)
m4.setRaw(.gatt, BatteryMerge.caseRole, 0x47, now: f0 + 50)
precondition(m4.value(BatteryMerge.caseRole) == 71 && m4.reading(BatteryMerge.caseRole, now: f0 + 51)!.source == .gatt)
precondition(m4.value(.gatt, BatteryMerge.caseRole) == 71 && m4.value(.adv, BatteryMerge.caseRole) == 70)
// Reconnection: GATT values go, broadcast values stay; switching pairs starts empty.
m4.clear(.gatt)
precondition(m4.value(.gatt, BatteryMerge.right) == nil && m4.value(BatteryMerge.right) == 100 && m4.value(BatteryMerge.caseRole) == 70)
precondition(BatteryMerge().reading(BatteryMerge.left) == nil && BatteryMerge().value(BatteryMerge.left) == nil)

// MARK: - Token association (weak-signal Buds4 Pro broadcaster)

let a0 = Date(timeIntervalSince1970: 1_800_100_000)
let noGATT = TokenAssociation.GATTLevels()
let rightAndCase = TokenAssociation.GATTLevels(caseLevel: 69, left: nil, right: 100)
let learnedByGATT = TokenAssociation.Decision.learn(b4Token, reason: "matches the connected earbud's GATT battery")
var assoc = TokenAssociation()
// GATT corroboration (case + right) learns even at -88 dBm.
precondition(assoc.observe(token: b4Token, rssi: -88, modelMatches: true, caseLevel: 69, left: 80, right: 100,
                           gatt: rightAndCase, now: a0) == learnedByGATT)
// Case alone, or a mismatching earbud, is not corroboration.
precondition(!TokenAssociation.corroborates(caseLevel: 69, left: 80, right: 99, gatt: rightAndCase))
precondition(!TokenAssociation.corroborates(caseLevel: 70, left: 80, right: 100, gatt: rightAndCase))
precondition(!TokenAssociation.corroborates(caseLevel: 69, left: nil, right: nil, gatt: TokenAssociation.GATTLevels(caseLevel: 69)))
precondition(TokenAssociation.corroborates(caseLevel: 69, left: 80, right: nil, gatt: TokenAssociation.GATTLevels(caseLevel: 69, left: 80)))
// Consistency without GATT: one token of the right model, ≥ 8 times over ≥ 20 s.
assoc = TokenAssociation()
for i in 0..<7 {
    if case .learn = assoc.observe(token: b4Token, rssi: -82, modelMatches: true, caseLevel: 69, left: 80, right: 100,
                                   gatt: noGATT, now: a0 + Double(i) * 4) { preconditionFailure("learned too early") }
}
if case .learn(let t, _) = assoc.observe(token: b4Token, rssi: -82, modelMatches: true, caseLevel: 69, left: 80, right: 100,
                                         gatt: noGATT, now: a0 + 28) { precondition(t == b4Token) } else { preconditionFailure("not learned") }
// ...but not when the model is not confirmed, or the signal is too weak on average.
var unconfirmed = TokenAssociation()
for i in 0..<12 {
    if case .learn = unconfirmed.observe(token: b4Token, rssi: -70, modelMatches: false, caseLevel: 69, left: 80, right: 100,
                                         gatt: noGATT, now: a0 + Double(i) * 4) { preconditionFailure("learned without model") }
}
var weak = TokenAssociation()
for i in 0..<12 {
    if case .learn = weak.observe(token: b4Token, rssi: -95, modelMatches: true, caseLevel: 69, left: 80, right: 100,
                                  gatt: noGATT, now: a0 + Double(i) * 4) { preconditionFailure("learned at -95 dBm") }
}
// Two candidate broadcasts and no GATT evidence: ambiguous, nothing learned.
var crowded = TokenAssociation()
_ = crowded.observe(token: otherToken, rssi: -80, modelMatches: true, caseLevel: 50, left: 50, right: 50, gatt: noGATT, now: a0)
for i in 0..<12 {
    let d = crowded.observe(token: b4Token, rssi: -80, modelMatches: true, caseLevel: 69, left: 80, right: 100,
                            gatt: noGATT, now: a0 + Double(i) * 4)
    if case .learn = d { preconditionFailure("learned while ambiguous") }
    if i == 11 { precondition(d == .ambiguous(2)) }
}
// ...GATT singles ours out; the other one is then refused.
precondition(crowded.observe(token: b4Token, rssi: -80, modelMatches: true, caseLevel: 69, left: 80, right: 100,
                             gatt: rightAndCase, now: a0 + 50) == learnedByGATT)
precondition(crowded.observe(token: otherToken, rssi: -80, modelMatches: true, caseLevel: 50, left: 50, right: 50,
                             gatt: rightAndCase, now: a0 + 51) == .wait("another token is corroborated by GATT"))
// Two corroborated candidates (identical levels): ambiguous.
var twins = TokenAssociation()
_ = twins.observe(token: otherToken, rssi: -80, modelMatches: true, caseLevel: 69, left: 80, right: 100, gatt: rightAndCase, now: a0)
precondition(twins.observe(token: b4Token, rssi: -80, modelMatches: true, caseLevel: 69, left: 80, right: 100,
                           gatt: rightAndCase, now: a0 + 1) == .ambiguous(2))
// A candidate not seen for longer than the window no longer competes; reset forgets everything.
var aging = TokenAssociation()
_ = aging.observe(token: otherToken, rssi: -80, modelMatches: true, caseLevel: 50, left: 50, right: 50, gatt: noGATT, now: a0)
precondition(aging.observe(token: b4Token, rssi: -80, modelMatches: true, caseLevel: 69, left: 80, right: 100,
                           gatt: rightAndCase, now: a0 + TokenAssociation.window + 5) == learnedByGATT)
precondition(aging.candidateCount == 1)
aging.reset()
precondition(aging.candidateCount == 0)

// Device switching: a learned token rejects the new pair until the selection is reset.
precondition(gate4(b4, learned: otherToken, rssi: -50).rejection == .tokenMismatch)
precondition(gate4(b4, learned: nil, rssi: -50).learnToken == b4Token)

// MARK: - Other-earbud identity policy

let ourName = "Galaxy Buds4 Pro (A1B2)"
precondition(EarbudIdentityPolicy.evaluate(name: ourName, ourName: ourName, isKnown: false, connectable: true,
                                           evidence: [.dataPathServiceData]) == .adopt(reason: "same name, Samsung data path in service data"))
if case .adopt = EarbudIdentityPolicy.evaluate(name: ourName, ourName: ourName, isKnown: false, connectable: true,
                                               evidence: [.connectedToPhoneWithDataPath]) {} else { preconditionFailure("phone-connected earbud not adopted") }
if case .candidate = EarbudIdentityPolicy.evaluate(name: ourName, ourName: ourName, isKnown: false, connectable: true,
                                                   evidence: [.leAudioServices]) {} else { preconditionFailure("LE Audio same-name should be a candidate") }
if case .candidate = EarbudIdentityPolicy.evaluate(name: ourName, ourName: ourName, isKnown: false, connectable: true,
                                                   evidence: []) {} else { preconditionFailure("same name alone should be a candidate") }
precondition(EarbudIdentityPolicy.evaluate(name: "Galaxy Buds4 Pro (FFFF)", ourName: ourName, isKnown: false, connectable: true,
                                           evidence: [.dataPathServiceData]) == .ignore)
precondition(EarbudIdentityPolicy.evaluate(name: ourName, ourName: ourName, isKnown: true, connectable: true,
                                           evidence: [.dataPathServiceData]) == .ignore)
precondition(EarbudIdentityPolicy.evaluate(name: ourName, ourName: ourName, isKnown: false, connectable: false,
                                           evidence: [.dataPathServiceData]) == .ignore)   // the battery broadcaster
precondition(EarbudIdentityPolicy.evaluate(name: ourName, ourName: nil, isKnown: false, connectable: true,
                                           evidence: [.dataPathServiceData]) == .ignore)

// MARK: - Sanitized export

let realID = UUID(uuidString: "9FD13A2B-1111-2222-3333-444455556666")!
let otherID = UUID(uuidString: "8E49AAAA-1111-2222-3333-444455556666")!
var sdiag = BLEDiagnostics()
sdiag.recordAdvertisement(peripheral: otherID, name: nil, rssi: -80, connectable: false, manufacturer: b4,
                          serviceData: [:], serviceUUIDs: [], verdict: gate4(b4, learned: b4Token), learnedToken: b4Token, now: f0)
sdiag.record(.connected, peripheral: realID, name: ourName, now: f0)
let rawText = "Connected to \(ourName) [9FD1]\n" + sdiag.json(context: BLEDiagnostics.Context(
    app: "Pinna test", model: "Galaxy Buds4 Pro", modelNumber: "SM-R640", firmware: "R640XXU0AZD2",
    learnedTokenHex: "AA BB CC DD EE 01", knownIdentities: [realID.uuidString], currentPeripheral: realID.uuidString), now: f0)
let sanitizer = DiagnosticsSanitizer(diagnostics: sdiag, identifiers: [realID], names: [ourName], tokenHexes: ["AA BB CC DD EE 01"])
let clean = sanitizer.apply(rawText)
for secret in [realID.uuidString, otherID.uuidString, ourName, "AA BB CC DD EE 01", "[9FD1]", "A1B2"] {
    precondition(!clean.contains(secret), "sanitized export still contains \(secret)")
}
// Identifiers sort 8E49… < 9FD1…, so the broadcaster is D001 and the connected earbud D002.
for pseudonym in ["D0010000-0000-4000-8000-000000000000", "D0020000-0000-4000-8000-000000000000",
                  "Earbuds-1", "F0 00 00 00 00 01", "[D002]"] {
    precondition(clean.contains(pseudonym), "sanitized export lacks \(pseudonym)")
}
precondition(clean.contains("75 00 42 09 81 02 14 15 06 21 01 08 17 0C 01 67"))    // non-identifying bytes kept
precondition(clean.contains("F0 00 00 00 00 01 45 50 64 00 05 04"))                 // token replaced inside the raw frame
precondition(clean.contains("\"model\" : \"Galaxy Buds4 Pro\"") && clean.contains("SM-R640"))
precondition(sanitizer.apply(rawText) == clean)                                      // consistent
precondition(DiagnosticsSanitizer(identifiers: [], names: ["Galaxy Buds4 Pro"], tokenHexes: ["00 00 00 00 00 00"]).apply("Galaxy Buds4 Pro 00 00 00 00 00 00")
             == "Galaxy Buds4 Pro 00 00 00 00 00 00")                                // model names and padding untouched
precondition(!DiagnosticsSanitizer.isTokenHex("AA BB") && DiagnosticsSanitizer.isTokenHex("AA BB CC DD EE 01"))

// MARK: - Protocol (Pinna 1.0)

func frameHex(_ d: Data) -> String { hex(d) }

// Frames verified by ear on SM-R630 over the BLE data path.
precondition(frameHex(BudsCommand.noise(.off).frame) == "FD 04 00 78 00 F0 81 DD")
precondition(frameHex(BudsCommand.noise(.anc).frame) == "FD 04 00 78 01 D1 91 DD")
precondition(frameHex(BudsCommand.noise(.ambient).frame) == "FD 04 00 78 02 B2 A1 DD")
precondition(frameHex(BudsCommand.noise(.adaptive).frame) == "FD 04 00 78 03 93 B1 DD")
precondition(FrameCodec.crc16([0x26]) == 0x44A4)
precondition(frameHex(FrameCodec.encode(id: 0x26)) == "FD 03 00 26 A4 44 DD")
precondition(frameHex(FrameCodec.encode(id: 0x88, payload: data("01 01 22"))) == "FD 06 00 88 01 01 22 DA 58 DD")
precondition(frameHex(FrameCodec.encode(id: 0x78, payload: data("01"), response: true)) == "FD 04 10 78 01 D1 91 DD")
precondition(FrameCodec.encode(id: 0x78, payload: data("01"), legacy: true).first == 0xFE)
precondition(FrameCodec.encode(id: 0x78, payload: data("01"), legacy: true).last == 0xEE)

// Strict decode: wrong markers, CRC or fragments are rejected.
precondition(FrameCodec.decode(data("FD 04 00 78 01 D1 91 DD"))?.id == 0x78)
precondition(FrameCodec.decode(data("FD 04 00 78 02 D1 91 DD")) == nil)
precondition(FrameCodec.decode(data("FD 04 00 78 01 D1 91 EE")) == nil)
precondition(FrameCodec.decode(data("FD 04 20 78 01 D1 91 DD")) == nil)
precondition(FrameCodec.decode(data("FD 04 90 88 00 31 92 DD"))?.isResponse == true)

// Real RFCOMM frames from SM-R630 (fw R630XXU0AZG2).
let realStatus = data("FD 40 00 61 04 08 64 64 01 01 33 4A 00 01 FF 22 00 00 54 01 54 01 07 00 04 C5 00 04 00 10 00 01 00 00 11 02 00 00 00 00 00 00 00 00 00 00 00 00 00 00 01 00 00 01 00 02 00 01 FF 01 01 00 00 00 00 2C 5A DD")
precondition(FrameCodec.decode(realStatus)?.id == 0x61)
let realNoise = data("FD 0B C0 77 00 33 01 00 0C 05 02 02 3D 3C DD")
precondition(FrameCodec.decode(realNoise)?.payload.count == 8)

// Payload layouts from Samsung's Buds3 Pro Manager plugin.
precondition(BudsCommand.ancOneEarbud(true, padded: true).payload == data("00 00 01"))
precondition(BudsCommand.ancOneEarbud(true, padded: false).payload == data("01"))
precondition(BudsCommand.seamless(true).payload == data("00"))
precondition(BudsCommand.inEarCalls(true).payload == data("00"))
precondition(BudsCommand.ancLevel(9, levels: 5).payload == data("04"))
precondition(BudsCommand.ambientLevel(-2, levels: 3).payload == data("00"))
precondition(BudsCommand.balance(40).payload == data("20"))
var touch = TouchSettings()
touch.enabled = false
precondition(BudsCommand.touch(touch, layout: .advancedLighting).payload == data("01 00 00 00 01 01 01 00 01 00"))
precondition(BudsCommand.touch(TouchSettings(), layout: .advancedLighting).payload == data("01 01 01 01 01 01 01 01 01 00"))
precondition(BudsCommand.touch(touch, layout: .advanced).payload == data("00 01 01 01 01 01 01"))
precondition(BudsCommand.touch(touch, layout: .single).payload == data("01"))

// Pinch-and-hold noise modes (0x79): left ANC+off, right ambient+off.
precondition(frameHex(BudsCommand.touchHoldNoiseModes(left: [.anc, .off], right: [.ambient, .off]).frame) == "FD 05 00 79 0C 05 51 53 DD")
precondition(BudsCommand.noiseModeMask([.anc, .off, .adaptive, .ambient]) == 0x0F)

// Custom equalizer (0x89): [9, bands…], signed −10…+10, clamped.
precondition(frameHex(BudsCommand.customEqualizer([1, -1, 0, 0, 0, 0, 0, 0, 14]).frame) == "FD 0D 00 89 09 01 FF 00 00 00 00 00 00 0A 45 08 DD")
precondition(BudsCommand.equalizer(6).payload == data("06"))
precondition(BudsModel.detect(modelNumber: "SM-R630").has(.customEqualizer))

// MARK: - Phase 4: Buds4 Pro commands (GalaxyBudsClient @591e724, PROTOCOL_EVIDENCE.md)

precondition(BudsCommand.sirenDetect(true).id == 0xDE && BudsCommand.sirenDetect(true).payload == data("01"))
precondition(BudsCommand.sirenDetect(false).payload == data("00"))
precondition(BudsCommand.voiceDetectTimeout(.seconds5).id == 0x7B && BudsCommand.voiceDetectTimeout(.seconds5).payload == data("00"))
precondition(BudsCommand.voiceDetectTimeout(.seconds10).payload == data("01"))
precondition(BudsCommand.voiceDetectTimeout(.seconds15).payload == data("02"))
precondition(VoiceDetectTimeout.allCases.map(\.seconds) == [5, 10, 15])
precondition(BudsCommand.customizeAmbient(AmbientCustomization()).id == 0x82)
precondition(BudsCommand.customizeAmbient(AmbientCustomization()).payload == data("00 01 01 02"))   // GBC-T capture values
precondition(BudsCommand.customizeAmbient(AmbientCustomization(enabled: true, left: 9, right: -1, tone: 7)).payload == data("01 02 00 04"))
precondition(BudsCommand.adaptiveEqualizer(true).id == 0xDA && BudsCommand.adaptiveVolume(true).id == 0xD9)
precondition(BudsCommand.equalizerRaw(7).payload == data("07") && BudsCommand.equalizerRaw(7).id == 0x86)
// 12-byte Buds4 layout, same case as GalaxyBudsClient's LockTouchpadTests.Encoder_UsesOfficialBuds4Layout.
var b4Touch = TouchSettings()
b4Touch.tap = true; b4Touch.doubleTap = false; b4Touch.tripleTap = true; b4Touch.hold = false
b4Touch.callsDoubleTap = true; b4Touch.callsHold = false; b4Touch.swipe = true
precondition(BudsCommand.earbudsControl(b4Touch, lighting: 2, quickLaunch: 3).payload == data("00 01 01 00 01 00 01 00 01 01 02 03"))
precondition(BudsCommand.earbudsControl(TouchSettings(), lighting: 0, quickLaunch: 0).payload.count == 12)
// Production gestures for Buds4 Pro stay on the 7-byte layout (the 12-byte one is lab only).
let buds4pro = BudsModel.detect(modelNumber: "SM-R640")
precondition(buds4pro.id == "buds4pro" && buds4pro.touchLayout == .advanced)
precondition(BudsCommand.touch(TouchSettings(), layout: buds4pro.touchLayout).payload.count == 7)
precondition(buds4pro.has(.sirenDetect) && buds4pro.has(.voiceDetectTimeout) && buds4pro.has(.ambientCustomize))
precondition(buds4pro.isExperimental(.sirenDetect) && !buds4pro.isExperimental(.voiceDetect))
precondition(buds4pro.refreshesCustomEqualizerAfterNoiseChange && !BudsModel.detect(modelNumber: "SM-R630").refreshesCustomEqualizerAfterNoiseChange)
// No other model gains the Phase 4 features (Buds3 Pro stays exactly as verified).
for m in BudsModel.all where m.id != "buds4pro" {
    precondition(!m.has(.sirenDetect) && !m.has(.voiceDetectTimeout) && !m.has(.ambientCustomize) && m.experimentalFeatures.isEmpty)
}

// MARK: - Requested settings: settings saved by 1.12.1 / Phase 3 still decode

let legacySettingsJSON = """
{"ancLevel":2,"ambientLevel":3,"voiceDetect":true,"ancOneEarbud":false,"equalizer":6,"customEqualizer":[1,2,3,4,5,6,7,8,9],
 "balance":16,"sidetone":false,"gamingMode":false,"pauseMediaOnRemove":true,"inEarCalls":true,"seamless":true,"neckStretch":false,
 "edgeVolume":false,"holdLeft":2,"holdRight":3,"touch":{"enabled":true,"tap":true,"doubleTap":false,"tripleTap":true,"hold":true,
 "callsDoubleTap":true,"callsHold":true,"swipe":true,"lighting":1},"noiseMode":1}
"""
let legacySettings = try! JSONDecoder().decode(BudsSettings.self, from: Data(legacySettingsJSON.utf8))
precondition(legacySettings.ambientLevel == 3 && legacySettings.equalizer == 6 && legacySettings.holdRight == 3 && legacySettings.noiseMode == .anc)
precondition(legacySettings.sirenDetect == nil && legacySettings.voiceDetectTimeout == nil && legacySettings.ambientCustomization == nil)
var phase4Settings = legacySettings
phase4Settings.sirenDetect = true
phase4Settings.voiceDetectTimeout = .seconds15
phase4Settings.ambientCustomization = AmbientCustomization(enabled: true, left: 2, right: 0, tone: 3)
let roundTrip = try! JSONDecoder().decode(BudsSettings.self, from: try! JSONEncoder().encode(phase4Settings))
precondition(roundTrip == phase4Settings)

// MARK: - Named EQ presets, import/export, A/B

var library = EQPresetLibrary()
precondition(library.save(name: "   ", bands: [1]) == nil)                      // empty names refused
let podcast = library.save(name: " Podcast ", bands: [0, 2, 4, 6, 8, 10, 12, -15])!
precondition(podcast.name == "Podcast" && podcast.bands == [0, 2, 4, 6, 8, 10, 10, -10, 0])   // trimmed, clamped, padded
library.save(name: "podcast", bands: [1, 1, 1, 1, 1, 1, 1, 1, 1])                 // same name: updated, not duplicated
precondition(library.presets.count == 1 && library.presets[0].bands == Array(repeating: 1, count: 9))
let bass = library.save(name: "Bass", bands: [6, 5, 4, 0, 0, 0, 0, 0, 0])!
precondition(!library.rename(bass.id, to: "PODCAST") && library.rename(bass.id, to: "Deep bass"))
for i in 0..<200 { library.save(name: "Preset \(i)", bands: [i % 21 - 10]) }  // no artificial limit
precondition(library.presets.count == 202)
// Export → import round trip into an empty library; names and bands survive, ids do not leak.
let exported = library.exportJSON(only: [bass.id])
precondition(!String(decoding: exported, as: UTF8.self).contains(bass.id.uuidString))
var other = EQPresetLibrary()
let imported = try! other.importJSON(exported)
precondition(imported.count == 1 && imported[0].name == "Deep bass" && imported[0].bands == [6, 5, 4, 0, 0, 0, 0, 0, 0])
_ = try! other.importJSON(exported)                                               // clash → "Deep bass (2)"
precondition(other.presets.map(\.name) == ["Deep bass", "Deep bass (2)"])
// Invalid files import nothing.
func importError(_ json: String) -> EQPresetLibrary.ImportError? {
    var lib = EQPresetLibrary()
    do { try lib.importJSON(Data(json.utf8)); return nil } catch { precondition(lib.presets.isEmpty); return error as? EQPresetLibrary.ImportError }
}
precondition(importError("not json") == .notJSON)
precondition(importError(#"{"format":"other/1","presets":[]}"#) == .unsupportedFormat("other/1"))
precondition(importError(#"{"format":"pinna-eq-presets/1","presets":[]}"#) == .noPresets)
precondition(importError(#"{"format":"pinna-eq-presets/1","presets":[{"name":"A","bands":[0,0,0,0,0,0,0,0,0]},{"name":"B","bands":[0,0,0]}]}"#) == .invalidPreset(index: 1))
precondition(importError(#"{"format":"pinna-eq-presets/1","presets":[{"name":"A","bands":[11,0,0,0,0,0,0,0,0]}]}"#) == .invalidPreset(index: 0))
precondition(importError(#"{"format":"pinna-eq-presets/1","presets":[{"name":" ","bands":[0,0,0,0,0,0,0,0,0]}]}"#) == .invalidPreset(index: 0))
// A/B comparison alternates between the two curves.
var ab = ABComparison(a: [1], b: [2])
precondition(ab.current == [1, 0, 0, 0, 0, 0, 0, 0, 0] && ab.showingA)
precondition(ab.toggle() == [2, 0, 0, 0, 0, 0, 0, 0, 0] && !ab.showingA)
precondition(ab.toggle() == [1, 0, 0, 0, 0, 0, 0, 0, 0])
// The stored library is Codable.
precondition(try! JSONDecoder().decode(EQPresetLibrary.self, from: JSONEncoder().encode(library)) == library)

// MARK: - Listening profiles

var commute = BudsSettings()
commute.noiseMode = .anc; commute.ambientLevel = 4; commute.voiceDetect = true; commute.sirenDetect = true
commute.equalizer = BudsCommand.customPreset; commute.customEqualizer = [3, 3, 3, 0, 0, 0, 0, 0, 0]; commute.balance = 14
let profile4 = ListeningProfile.capture(name: "Commute", from: commute, model: buds4pro)
precondition(profile4.noiseMode == .anc && profile4.ancLevel == nil)            // Buds4 Pro: no ANC level slider
precondition(profile4.sirenDetect == true && profile4.customBands == [3, 3, 3, 0, 0, 0, 0, 0, 0])
let ids4 = profile4.steps(for: buds4pro).map(\.command.id)
precondition(ids4 == [0x78, 0x84, 0x7A, 0xDE, 0x89, 0x86, 0x8F])                 // noise first, curve after it
precondition(profile4.steps(for: buds4pro).allSatisfy { CommandSafety.isAllowed($0.command) })
// On a model without siren detect or custom EQ those steps are skipped, never improvised.
let buds2 = BudsModel.detect(modelNumber: "SM-R177")
precondition(!profile4.steps(for: buds2).map(\.command.id).contains(0xDE) && !profile4.steps(for: buds2).map(\.command.id).contains(0x89))
// Applying records only what was sent.
var applied = BudsSettings()
var sentIDs: [UInt8] = []
let result = profile4.apply(for: buds4pro, to: &applied) { c in sentIDs.append(c.id); return c.id != 0xDE }   // siren write fails
precondition(result.sent == 6 && result.failed == 1)
precondition(applied.noiseMode == .anc && applied.sirenDetect == nil && applied.equalizer == BudsCommand.customPreset && applied.balance == 14)
var nothing = BudsSettings()
let noneSent = profile4.apply(for: buds4pro, to: &nothing) { _ in false }
precondition(noneSent.sent == 0 && noneSent.failed == 7 && nothing == BudsSettings())
// Fields left nil are untouched; out-of-range presets are not sent.
precondition(ListeningProfile(name: "Quiet", noiseMode: .anc).steps(for: buds4pro).map(\.command.id) == [0x78])
precondition(ListeningProfile(name: "Bad", equalizer: 9).steps(for: buds4pro).isEmpty)
precondition(ListeningProfile(name: "Custom without curve", equalizer: BudsCommand.customPreset).steps(for: buds4pro).isEmpty)
precondition(try! JSONDecoder().decode(ListeningProfile.self, from: JSONEncoder().encode(profile4)) == profile4)

// MARK: - Command safety

for id in CommandSafety.forbidden { precondition(!CommandSafety.isAllowed(id)) }
precondition(CommandSafety.allowed.isDisjoint(with: CommandSafety.forbidden))
for id: UInt8 in [0x50, 0xB4, 0xBE, 0x15, 0x20, 0x2A, 0xCF, 0x60, 0x61, 0x88, 0x9D, 0x7C, 0x97, 0x64] {
    precondition(!CommandSafety.isAllowed(id))                       // reset, FOTA, debug, status, fit test, spatial, voice
}
// Everything the app and the lab can send is on the allowlist.
let everyCommand: [BudsCommand] = [
    .noise(.anc), .ancLevel(1, levels: 5), .ambientLevel(1, levels: 5), .voiceDetect(true), .ancOneEarbud(true, padded: true),
    .equalizer(1), .customEqualizer([0]), .balance(16), .sidetone(true), .gamingMode(true), .pauseMediaOnRemove(true),
    .inEarCalls(true), .seamless(true), .neckStretch(true), .edgeVolume(true), .touchHold(left: 2, right: 2),
    .touchHoldNoiseModes(left: [.anc], right: [.anc]), .find(true), .find(false), .touch(TouchSettings(), layout: .advanced),
    .sirenDetect(true), .voiceDetectTimeout(.seconds10), .customizeAmbient(AmbientCustomization()),
    .adaptiveEqualizer(true), .adaptiveVolume(true), .equalizerRaw(7), .earbudsControl(TouchSettings(), lighting: 0, quickLaunch: 0),
]
for c in everyCommand { precondition(CommandSafety.isAllowed(c), c.name) }
for m in BudsModel.all + [.unknown] {
    for t in FeatureTest.all(for: m) { for step in t.steps { for c in step.commands { precondition(CommandSafety.isAllowed(c), c.name) } } }
}

// Model detection.
precondition(BudsModel.detect(modelNumber: "SM-R630").id == "buds3pro")
precondition(BudsModel.detect(modelNumber: "SM-R530").id == "buds3")
precondition(BudsModel.detect(modelNumber: nil, name: "Galaxy Buds3 Pro (A1B2)").id == "buds3pro")
precondition(BudsModel.detect(modelNumber: nil, name: "Buds3 (A1B2)").id == "buds3")
precondition(BudsModel.detect(modelNumber: nil, name: "My Earbuds").id == "unknown")
precondition(BudsModel.detect(colorID: 340).id == "buds3pro")
precondition(AdvertisementDecoder.modelColorID(frame) == 340)
precondition(Set(BudsModel.all.map(\.id)).count == BudsModel.all.count)
for m in BudsModel.all { precondition(m.noiseModes.first == .off) }

// Battery merge: the newest change wins; re-reads of an old value don't count.
let t0 = Date(timeIntervalSince1970: 0)
var merge = BatteryMerge()
merge.set(.gatt, BatteryMerge.caseRole, 43, now: t0)
precondition(merge.value(BatteryMerge.caseRole) == 43)
merge.set(.adv, BatteryMerge.caseRole, 60, now: t0 + 10)        // open case broadcasts fresh level
precondition(merge.value(BatteryMerge.caseRole) == 60)
merge.set(.gatt, BatteryMerge.caseRole, 43, now: t0 + 20)       // periodic re-read, unchanged
precondition(merge.value(BatteryMerge.caseRole) == 60)
merge.clear(.gatt)
precondition(!merge.hasGATT)
merge.set(.gatt, BatteryMerge.caseRole, 43, now: t0 + 30)       // reconnect, same stale value
precondition(merge.value(BatteryMerge.caseRole) == 60)
merge.set(.gatt, BatteryMerge.caseRole, 59, now: t0 + 40)       // real change
precondition(merge.value(BatteryMerge.caseRole) == 59)
merge.set(.gatt, BatteryMerge.left, 255, now: t0)               // unavailable
precondition(merge.value(BatteryMerge.left) == nil)
merge.set(.adv, BatteryMerge.right, 100, now: t0)
precondition(merge.value(BatteryMerge.right) == 100 && merge.hasGATT)

// Low battery: once at 15 %, not again until charged above 20 %.
var watch = LowBatteryWatch()
precondition(!watch.shouldAlert(BatteryMerge.left, 16))
precondition(watch.shouldAlert(BatteryMerge.left, 15))
precondition(!watch.shouldAlert(BatteryMerge.left, 14))
precondition(!watch.shouldAlert(BatteryMerge.left, 18))
precondition(!watch.shouldAlert(BatteryMerge.left, 15))
precondition(watch.shouldAlert(BatteryMerge.right, 9))          // per earbud
precondition(!watch.shouldAlert(BatteryMerge.left, 21))
precondition(watch.shouldAlert(BatteryMerge.left, 15))
precondition(!watch.shouldAlert(BatteryMerge.left, nil))

// Battery history: record changes, plus a heartbeat every 10 min.
let h0 = Date(timeIntervalSince1970: 1_700_000_000)
func sample(_ minutes: Double, _ l: Int?, _ r: Int? = nil, _ c: Int? = nil) -> BatterySample {
    BatterySample(time: h0 + minutes * 60, left: l, right: r, caseLevel: c)
}
precondition(BatteryStats.shouldRecord(sample(0, 80), after: nil))
precondition(!BatteryStats.shouldRecord(sample(0, nil), after: nil))
precondition(!BatteryStats.shouldRecord(sample(5, 80), after: sample(0, 80)))
precondition(BatteryStats.shouldRecord(sample(5, 79), after: sample(0, 80)))
precondition(BatteryStats.shouldRecord(sample(10, 80), after: sample(0, 80)))
precondition(!BatteryStats.shouldRecord(sample(0, 79), after: sample(0, 80)))   // same second

// Compact file format round-trips, unknown stays unknown.
let stored = [sample(0, 80, nil, 44), sample(3, 79, 81, nil)]
let decoded = try! JSONDecoder().decode([BatterySample].self, from: JSONEncoder().encode(stored))
precondition(decoded == stored)
precondition(String(data: try! JSONEncoder().encode([sample(0, 80, nil, 44)]), encoding: .utf8) == "[[1700000000,80,-1,44]]")

// Runs break on a gap over 30 min and on a missing value.
let gappy = [sample(0, 90), sample(10, 89), sample(50, 88), sample(55, nil), sample(60, 87)]
precondition(BatteryStats.runs(gappy, .left).map(\.count) == [2, 1, 1])

// Drain: 100 % in the open case for an hour (charging), then 1 % every 4 min = 15 %/h.
var day: [BatterySample] = [sample(0, 97), sample(20, 98), sample(40, 99), sample(60, 100)]
for i in 1...20 { day.append(sample(60 + Double(i) * 4, 100 - i)) }
let rate = BatteryStats.drainPerHour(day, .left)!
precondition(abs(rate - 15) < 0.01, "rate \(rate)")
let est = BatteryStats.estimate(day, .left)!
precondition(est.level == 80 && !est.charging)
precondition(abs(est.remaining! - 80.0 / 15 * 3600) < 1)
precondition(BatteryStats.drainPerHour(Array(day.prefix(7)), .left) == nil)   // 2 % is not enough
precondition(BatteryStats.estimate(day, .right) == nil)
// Back in the case: a rise means charging, no time left.
day.append(sample(150, 81))
precondition(BatteryStats.estimate(day, .left)!.charging)
precondition(BatteryStats.estimate(day, .left)!.remaining == nil)
precondition(abs(BatteryStats.drainPerHour(day, .left)! - 15) < 0.01)

// Chart points: thinned per bucket, each run keeps its first and last point.
let pts = BatteryStats.chartPoints(day, .left, from: h0, to: h0 + 86400, maxPoints: 24)   // 1 h buckets
precondition(pts.first!.level == 97 && pts.last!.level == 81)
precondition(pts.count < day.count && Set(pts.map { $0.run }) == [0])

// Guided test: unique ids, report marks, only features the model has.
for m in BudsModel.all + [.unknown] {
    let tests = FeatureTest.all(for: m)
    precondition(Set(tests.map { $0.id }).count == tests.count)
    for t in tests { precondition(Set(t.steps.map { $0.label }).count == t.steps.count) }
}
let core = BudsModel.detect(modelNumber: nil, name: "Galaxy Buds Core")
precondition(core.id == "budscore" && !FeatureTest.all(for: core).contains { $0.kind == .adaptive || $0.kind == .lighting })
var coreLab = LabSession(key: LabDeviceKey(modelID: core.id))
coreLab.observe("anc", .confirmed)
coreLab.observe("find", .didNotWork)
let testReport = coreLab.report(tests: FeatureTest.all(for: core), modelName: core.name)
precondition(testReport.contains("✅ ANC (anc)") && testReport.contains("❌ Find earbuds (find)") && testReport.contains("▫️ Ambient (ambient)"))

// Compatibility lab: Buds4 Pro probes are experimental, allowlisted and only on Buds4 Pro.
let b4Model = BudsModel.detect(modelNumber: "SM-R640", name: nil)
precondition(b4Model.id == "buds4pro")
let b4Tests = FeatureTest.all(for: b4Model)
let labKinds: Set<FeatureTest.Kind> = [.sirenDetect, .voiceDetectTimeout, .ambientCustomize, .adaptiveEqualizer, .adaptiveVolume,
                                       .ancStrengthRaw, .customPresetIndex, .gestures12]
precondition(Set(b4Tests.filter(\.experimental).map(\.kind)) == labKinds)
for m in BudsModel.all where m.id != "buds4pro" { precondition(!FeatureTest.all(for: m).contains { $0.experimental }) }
for t in b4Tests { for step in t.steps { for c in step.commands { precondition(CommandSafety.isAllowed(c), c.name) } } }
// Only the 12-byte gestures probe needs confirmation; it never sends lighting or quick launch other than 0.
precondition(b4Tests.filter { $0.warning != nil }.map(\.kind) == [.gestures12])
for step in b4Tests.first(where: { $0.kind == .gestures12 })!.steps {
    precondition(step.commands.allSatisfy { $0.id == 0x90 && $0.payload.count == 12 && $0.payload[10] == 0 && $0.payload[11] == 0 })
}
// Raw ANC level is limited to 0…4; custom preset index probes send 6 and 7 after the curve.
precondition(BudsCommand.ancLevelRaw(9).payload == Data([4]) && BudsCommand.ancLevelRaw(0).payload == Data([0]))
let indexSteps = b4Tests.first(where: { $0.kind == .customPresetIndex })!.steps
precondition(indexSteps.map { $0.commands.map(\.id) } == [[0x89, 0x86], [0x89, 0x86]])
precondition(indexSteps.map { $0.commands[1].payload } == [Data([6]), Data([7])])

// Restore: what the app shows, the Samsung default where documented, nil where unknown.
let shown = BudsSettings()
func restore(_ k: FeatureTest.Kind, _ v: BudsSettings = shown) -> [BudsCommand]? {
    FeatureTest.restoreCommands(k, model: b4Model, values: v, customBands: [0, 0, 0, 0, 0, 0, 0, 0, 0], holdModes: ([.anc, .ambient], [.anc, .ambient]))
}
precondition(restore(.sirenDetect)!.map(\.payload) == [Data([0])])
var sirenOn = shown; sirenOn.sirenDetect = true
precondition(restore(.sirenDetect, sirenOn)!.map(\.payload) == [Data([1])])
precondition(restore(.adaptiveEqualizer) == nil && restore(.adaptiveVolume) == nil)
precondition(restore(.voiceDetectTimeout)!.map(\.id) == [BudsCommand.voiceDetect(false).id])
var timeout = shown; timeout.voiceDetectTimeout = .seconds15
precondition(restore(.voiceDetectTimeout, timeout)!.last!.payload == Data([2]))
precondition(restore(.gestures12)!.map(\.id) == [BudsCommand.touch(TouchSettings(), layout: b4Model.touchLayout).id])
for t in b4Tests { _ = restore(t.kind) }   // every kind is handled

// Lab session: a write is not an observation; a new write clears the old observation.
var lab = LabSession(key: LabDeviceKey(modelID: b4Model.id, modelNumber: "SM-R640", firmware: "R640XXU0AYK1"))
let siren = b4Tests.first { $0.kind == .sirenDetect }!
precondition(lab.outcome(siren.id) == .notTested && lab.testedCount == 0)
lab.recordWrite(siren.id, step: "On", commands: siren.steps[0].commands, results: [true], model: b4Model, now: Date(timeIntervalSince1970: 0))
precondition(lab.outcome(siren.id) == .writeSent && lab.record(siren.id)!.frames == [LabSession.frameHex(.sirenDetect(true), model: b4Model)])
precondition(LabSession.frameHex(.sirenDetect(true), model: b4Model).hasPrefix("FD ") && LabSession.frameHex(.sirenDetect(true), model: b4Model).hasSuffix(" DD"))
lab.observe(siren.id, .partial)
precondition(lab.outcome(siren.id) == .partial && lab.testedCount == 1)
lab.recordWrite(siren.id, step: "Off", commands: siren.steps[1].commands, results: [false], model: b4Model)
precondition(lab.outcome(siren.id) == .writeFailed && lab.record(siren.id)!.observation == nil)
lab.recordWrite(siren.id, step: "Off", commands: siren.steps[1].commands, results: [], model: b4Model)
precondition(lab.outcome(siren.id) == .writeFailed)
lab.observe(siren.id, .uncertain)
lab.setNote(siren.id, "  Galaxy Buds4 Pro (A1B2) beeped  ")
precondition(lab.record(siren.id)!.note == "Galaxy Buds4 Pro (A1B2) beeped")
lab.observe("anc", .confirmed); lab.observe("anc", nil)
precondition(lab.record("anc") == nil)       // nothing left: no empty record
// Export: model, number and firmware; notes sanitized; experimental marked; JSON parses.
let san = DiagnosticsSanitizer(identifiers: [], names: ["Galaxy Buds4 Pro (A1B2)"], tokenHexes: [])
let labReport = lab.report(tests: b4Tests, modelName: b4Model.name, sanitize: san.apply)
precondition(labReport.contains("SM-R640 fw R640XXU0AYK1") && labReport.contains("❔ 🧪 Siren detect (sirenDetect)"))
precondition(labReport.contains("note: Earbuds-1 beeped") && !labReport.contains("A1B2"))
let labJSON = try! JSONSerialization.jsonObject(with: lab.exportJSON(tests: b4Tests, sanitize: san.apply)) as! [String: Any]
precondition(labJSON["format"] as? String == "pinna-lab-results/1" && labJSON["firmware"] as? String == "R640XXU0AYK1")
precondition(!String(decoding: lab.exportJSON(tests: b4Tests, sanitize: san.apply), as: UTF8.self).contains("A1B2"))
// Persistence per model, number and firmware.
let labDefaults = UserDefaults(suiteName: "pinna.tests.lab")!
labDefaults.removePersistentDomain(forName: "pinna.tests.lab")
lab.save(to: labDefaults)
precondition(LabSession.load(lab.key, from: labDefaults) == lab)
precondition(LabSession.load(LabDeviceKey(modelID: b4Model.id, modelNumber: "SM-R640", firmware: "OTHER"), from: labDefaults).testedCount == 0)
precondition(lab.key.storageKey == "pinna.lab.buds4pro.SM-R640.R640XXU0AYK1")
lab.clear(); lab.save(to: labDefaults)
precondition(labDefaults.data(forKey: lab.key.storageKey) == nil)

print("Pinna protocol, model and advertisement tests passed")
