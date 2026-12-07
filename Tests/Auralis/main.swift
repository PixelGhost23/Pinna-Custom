import Foundation

// Auralis presentation tests. No UI framework and no Bluetooth: compiled with the protocol layer,
// the shared tokens and Sources/UI/Auralis/Core. Run from the repository root:
//   swiftc Sources/Protocol/*.swift Sources/App/Localization.swift Sources/Shared/AuralisTokens.swift \
//     Sources/UI/Auralis/Core/*.swift Tests/Auralis/main.swift -o /tmp/auralis-tests && /tmp/auralis-tests

var checks = 0
func check(_ ok: Bool, _ what: String, line: Int = #line) {
    checks += 1
    if !ok { print("FAILED (line \(line)): \(what)"); exit(1) }
}

let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
func file(_ path: String) -> URL { root.appendingPathComponent(path) }
func exists(_ path: String) -> Bool { FileManager.default.fileExists(atPath: file(path).path) }
func json(_ path: String) -> Any? { (try? Data(contentsOf: file(path))).flatMap { try? JSONSerialization.jsonObject(with: $0) } }

// MARK: Tokens match the Gate 3 tokens.json exactly

if let tokens = json("design/auralis-gate3/tokens/tokens.json") as? [String: Any],
   let colors = tokens["color"] as? [String: [String: Any]] {
    var compared = 0
    for token in AuralisToken.allCases {
        guard let entry = colors[token.rawValue],
              let dark = entry["dark"] as? String, let light = entry["light"] as? String,
              dark.hasPrefix("#"), light.hasPrefix("#") else { continue }
        check(token.hex.dark.uppercased() == dark.uppercased(), "\(token) dark \(token.hex.dark) vs \(dark)")
        check(token.hex.light.uppercased() == light.uppercased(), "\(token) light \(token.hex.light) vs \(light)")
        compared += 1
    }
    check(compared >= 15, "compared \(compared) solid tokens")
} else {
    check(false, "tokens.json readable")
}
for token in AuralisToken.allCases {
    check(AuralisToken.components(token.hex.dark) != nil && AuralisToken.components(token.hex.light) != nil, "\(token) parses")
    if let hc = token.highContrastHex {
        check(AuralisToken.components(hc.dark) != nil && AuralisToken.components(hc.light) != nil, "\(token) contrast parses")
    }
}
check(AuralisToken.components("#5BD3E3")! == (r: 91 / 255, g: 211 / 255, b: 227 / 255, a: 1), "6-digit hex")
check(abs(AuralisToken.components("#FFFFFF14")!.a - 0x14 / 255) < 1e-9, "8-digit hex alpha")
check(AuralisToken.components("nope") == nil, "malformed hex")

// MARK: Navigation and deep links

check(AuralisTab.allCases.map(\.rawValue) == ["home", "sound", "controls", "battery", "settings"], "tab order")
for tab in AuralisTab.allCases {
    let parsed = DeepLink.parse(DeepLink.url(tab))
    check(parsed?.tab == tab && parsed?.path == [], "root link \(tab)")
}
check(DeepLink.parse(URL(string: "auralis://battery/history")!)?.path == [.batteryHistory], "battery history link")
check(DeepLink.parse(URL(string: "auralis://sound/eq")!)?.path == [.eqEditor(presetID: nil)], "eq link")
check(DeepLink.parse(URL(string: "auralis://controls/gestures")!)?.path == [.gestures], "gestures link")
check(DeepLink.parse(URL(string: "AURALIS://Settings/Devices")!)?.path == [.devices], "case-insensitive link")
check(DeepLink.parse(URL(string: "auralis://nowhere")!) == nil, "unknown tab")
check(DeepLink.parse(URL(string: "pinna://home")!) == nil, "other scheme")
check(DeepLink.parse(URL(string: "auralis://settings/lab")!)?.path == [], "lab is not reachable by link")
check(DeepLink.parse(URL(string: "auralis://settings/developer")!)?.path == [], "developer is not reachable by link")
check(Route.eqEditor(presetID: nil).hidesTabBar && Route.profileEditor(nil).hidesTabBar && !Route.devices.hidesTabBar, "tab bar")

// MARK: Connection states stay distinct; only "connected" can send

let phases: [ConnectionPhase] = [.connected, .connecting, .searching, .notPicked, .batteryOnly, .bluetoothOff, .unauthorized]
check(Set(phases.map(\.statusText)).count == phases.count, "distinct status texts")
check(phases.filter(\.canControl) == [.connected], "only connected controls")
check(phases.filter(\.opensSystemSettings) == [.bluetoothOff, .unauthorized], "settings shortcut")
check(ConnectionPhase.connected.bannerTitle == nil && phases.dropFirst().allSatisfy { $0.bannerTitle != nil }, "banners")

// MARK: Battery: 120 s freshness, last known, missing, low

check(BatteryMerge.freshInterval == 120, "freshness unchanged")
let freshLeft = BatteryCellState(part: .left, value: 80, fresh: [BatteryMerge.left])
check(!freshLeft.isLastKnown && freshLeft.statusText == nil && freshLeft.numberText == "80", "fresh value")
let oldRight = BatteryCellState(part: .right, value: 80, fresh: [BatteryMerge.left])
check(oldRight.isLastKnown && oldRight.statusText == L("Last known"), "last known")
let missingCase = BatteryCellState(part: .caseLevel, value: nil, fresh: [])
check(missingCase.isMissing && missingCase.numberText == "—" && missingCase.statusText == L("Not reported"), "missing case")
check(BatteryCellState.lowThreshold == 15, "low threshold")
check(BatteryCellState(part: .left, value: 15, fresh: [BatteryMerge.left]).isLow, "15 is low")
check(!BatteryCellState(part: .left, value: 16, fresh: [BatteryMerge.left]).isLow, "16 is not low")
check(!BatteryCellState(part: .left, value: 10, fresh: []).isLow, "a stale value isn't called low")
check(BatteryCellState(part: .left, value: 10, fresh: [BatteryMerge.left]).accessibilityLabel.contains(L("low")), "low read aloud")
check(BatteryFreshness.isStale(values: [80, nil, nil], fresh: []), "stale plate")
check(!BatteryFreshness.isStale(values: [nil, nil, nil], fresh: []), "nothing shown isn't stale")
check(!BatteryFreshness.isStale(values: [80, 80, nil], fresh: [BatteryMerge.right]), "fresh plate")
let now = Date()
check(BatteryFreshness.updatedText(nil, now: now) == L("Waiting for a reading"), "waiting")
check(BatteryFreshness.updatedText(now.addingTimeInterval(-30), now: now) == L("Updated just now"), "just now")
check(BatteryFreshness.updatedText(now.addingTimeInterval(-240), now: now) == L("Updated %ld min ago", 4), "minutes")

// MARK: Requested versus reported

check(SendOutcome.sent(now).text == L("Sent") && !SendOutcome.sent(now).isFailure, "sent, never applied")
check(SendOutcome.notConnected.isFailure && SendOutcome.notSent.isFailure && SendOutcome.idle.text == nil, "failures")
check(ValueOrigin.requested.caption == L("Set by Auralis"), "requested caption")
check(ValueOrigin.reported.caption != ValueOrigin.requested.caption, "reported differs")
check(BalanceText.text(16) == L("Center") && BalanceText.range == 0...32, "balance")
check(VolumeText.percent(255) == 100 && VolumeText.percent(0) == 0 && VolumeText.percent(300) == 100, "volume percent")
check(LevelText.of(2, levels: 4) == L("%ld of %ld", 2, 4), "level text")

// MARK: EQ: quantised through the existing builder, requested gain only

check(EQMath.bandCount == 9, "nine bands")
check(EQMath.quantize(3.4) == 3 && EQMath.quantize(-12) == -10 && EQMath.quantize(10.6) == 10, "quantize")
check(EQMath.gain(atY: 0, height: 200) == 10 && EQMath.gain(atY: 200, height: 200) == -10 && EQMath.gain(atY: 100, height: 200) == 0, "gain mapping")
check(EQMath.approximatePresetCurves.allSatisfy { $0.count == 9 && $0.allSatisfy(EQMath.range.contains) }, "preset curves")
let b4 = BudsModel.all.first { $0.id == "buds4pro" }!
check(EQMath.presetNames(for: b4).count == (b4.has(.customEqualizer) ? 7 : 6), "preset names")
check(BudsCommand.customPreset == 6, "custom slot unchanged (not guessed)")

// MARK: Capability gating

check(ConsumerCapabilities.customEQSlotUnverified(b4) == b4.has(.customEqualizer), "Buds4 Pro custom EQ marked experimental")
check(!ConsumerCapabilities.showsSwipe(b4) || b4.touchLayout == .advancedLighting, "swipe only where supported")
for kind in ConsumerCapabilities.labOnlyTests {
    check(FeatureTest.all(for: b4).filter { $0.kind == kind }.allSatisfy(ConsumerCapabilities.needsUnverifiedPermission), "lab-only \(kind)")
}
for test in FeatureTest.all(for: b4) where test.experimental {
    check(ConsumerCapabilities.needsUnverifiedPermission(test), "experimental \(test.kind) gated")
}
for m in BudsModel.all {
    check(ConsumerCapabilities.showsAncStrength(m) == (m.has(.ancLevel) && m.ancLevels > 1), "anc strength \(m.id)")
}
check(HoldAction.displayOrder.count == HoldAction.allCases.count, "hold actions")

// MARK: Profiles: active only while nothing changed

let profile = ListeningProfile(name: "Commute", noiseMode: .anc, voiceDetect: false, equalizer: 1)
var settings = BudsSettings()
check(ProfileMatch.state(of: profile, activeID: nil, settings: settings, model: b4) == .none, "not applied")
for step in profile.steps(for: b4) { step.update(&settings) }
check(ProfileMatch.state(of: profile, activeID: profile.id, settings: settings, model: b4) == .active, "active")
settings.equalizer = 3
check(ProfileMatch.state(of: profile, activeID: profile.id, settings: settings, model: b4) == .changedSinceApplied, "changed")
check(!ProfileMatch.matches(ListeningProfile(name: "Empty"), settings: settings, model: b4), "empty never matches")

// MARK: Saved data: Home layout and settings stay readable

let phase4Layout = ["battery", "volume", "noise", "equalizer", "tiles", "menu"]
let introduced = HomeSectionOrder.introducingProfiles(phase4Layout)
check(introduced == ["battery", "volume", "noise", "profiles", "equalizer", "tiles", "menu"], "profiles introduced once")
check(HomeSectionOrder.introducingProfiles(introduced) == introduced, "idempotent")
check(HomeSectionOrder.visible(introduced) == ["battery", "noise", "profiles", "tiles"], "visible sections")
let moved = HomeSectionOrder.move("tiles", up: true, in: introduced)
check(HomeSectionOrder.visible(moved) == ["battery", "noise", "tiles", "profiles"], "move up")
check(moved.contains("volume") && moved.contains("equalizer") && moved.last == "menu", "Phase 4 cards kept")
check(HomeSectionOrder.move("battery", up: true, in: introduced) == introduced, "no move past top")
let hidden = HomeSectionOrder.setVisible("noise", false, in: introduced)
check(HomeSectionOrder.hidden(hidden) == ["noise"], "hide")
check(HomeSectionOrder.setVisible("noise", true, in: hidden).last == "menu", "show before menu")
check(HomeSectionOrder.setVisible("menu", false, in: introduced) == introduced, "menu can't be hidden here")

// BudsSettings saved before Phase 4 (no Phase 4 fields) still decodes, and round-trips.
let roundTrip = try! JSONEncoder().encode(BudsSettings())
var oldObject = try! JSONSerialization.jsonObject(with: roundTrip) as! [String: Any]
for key in ["sirenDetect", "voiceDetectTimeout", "ambientCustomization"] { oldObject.removeValue(forKey: key) }
oldObject["equalizer"] = 6
oldObject["voiceDetect"] = true
let oldDecoded = try? JSONDecoder().decode(BudsSettings.self, from: JSONSerialization.data(withJSONObject: oldObject))
check(oldDecoded?.equalizer == 6 && oldDecoded?.voiceDetect == true && oldDecoded?.sirenDetect == nil, "pre-Phase 4 settings")
check((try? JSONDecoder().decode(BudsSettings.self, from: roundTrip)) == BudsSettings(), "settings round trip")

// MARK: Brand assets

let iconSet = "Assets.xcassets/AppIcon.appiconset/"
if let icon = json(iconSet + "Contents.json") as? [String: Any], let images = icon["images"] as? [[String: Any]] {
    let files = images.compactMap { $0["filename"] as? String }
    check(files.count == 3, "light, dark and tinted icons")
    check(files.allSatisfy { exists(iconSet + $0) }, "icon files exist")
    let appearances = images.compactMap { ($0["appearances"] as? [[String: String]])?.first?["value"] }
    check(Set(appearances) == ["dark", "tinted"], "dark and tinted variants")
} else {
    check(false, "AppIcon Contents.json")
}
for set in ["Brand/AuralisSymbol", "Brand/AuralisSymbolTemplate", "Brand/AuralisLockup"] {
    check(exists("Assets.xcassets/\(set).imageset/Contents.json"), set)
}
for finish in ["Graphite", "Silver"] {
    var names = ["Case\(finish)", "Case\(finish)NotReported"]
    for side in ["Left", "Right"] { names += ["Bud\(finish)\(side)", "Bud\(finish)\(side)Pinch"] }
    for name in names {
        let dir = "Assets.xcassets/Hardware/\(name).imageset/"
        let files = ((json(dir + "Contents.json") as? [String: Any])?["images"] as? [[String: Any]])?.compactMap { $0["filename"] as? String } ?? []
        check(!files.isEmpty && files.allSatisfy { exists(dir + $0) }, "hardware art \(name)")
    }
}
for glyph in ["NoiseOff", "NoiseAmbient", "NoiseAdaptive", "NoiseAnc"] {
    check(exists("Assets.xcassets/Glyphs/\(glyph).imageset/Contents.json"), "glyph \(glyph)")
}
check(exists("LICENSE") && exists("LICENSES/InterTight-OFL.txt"), "licences kept")
check((try? String(contentsOf: file("LICENSE"), encoding: .utf8))?.contains("Copyright (c) 2026 ZASAonSK") == true, "Pinna MIT copyright")

// MARK: Localisation tables: identical keys, Auralis name in permissions text

func keys(_ path: String) -> Set<String> {
    guard let text = try? String(contentsOf: file(path), encoding: .utf8) else { return [] }
    let regex = try! NSRegularExpression(pattern: #"^"((?:[^"\\]|\\.)*)" = "#, options: .anchorsMatchLines)
    return Set(regex.matches(in: text, range: NSRange(text.startIndex..., in: text)).compactMap {
        Range($0.range(at: 1), in: text).map { String(text[$0]) }
    })
}
let languages = (try? FileManager.default.contentsOfDirectory(atPath: file("Sources/Resources").path))?.filter { $0.hasSuffix(".lproj") } ?? []
check(languages.count == 12, "12 languages")
let english = keys("Sources/Resources/en.lproj/Localizable.strings")
check(english.count > 100, "English table")
for lang in languages {
    check(keys("Sources/Resources/\(lang)/Localizable.strings") == english, "\(lang) keys")
    let plist = (try? String(contentsOf: file("Sources/Resources/\(lang)/InfoPlist.strings"), encoding: .utf8)) ?? ""
    check(plist.contains("Auralis") && !plist.contains("Pinna"), "\(lang) Bluetooth text names Auralis")
}
// Keys the preserved code paths rely on are still translated.
for key in ["Battery", "Noise control", "Equalizer", "Diagnostics", "Low battery alert", "Clear saved settings"] {
    check(english.contains(key), "key \(key)")
}

print("Auralis presentation tests passed (\(checks) checks)")
