import Foundation

// App-native sound features (Phase 4). Pure Foundation: no Bluetooth, no UI, fully unit-tested.
// They only *compose* existing, allowlisted commands (`BudsCommand`, `CommandSafety`).

/// A named custom equalizer curve: 9 bands, −10…+10, lowest frequency first.
struct EQPreset: Codable, Equatable, Identifiable {
    var id: UUID
    var name: String
    var bands: [Int]

    init(id: UUID = UUID(), name: String, bands: [Int]) {
        self.id = id
        self.name = name
        self.bands = EQPreset.normalized(bands)
    }

    /// Exactly `BudsCommand.customBands.count` values, each clamped to −10…+10, missing ones flat.
    static func normalized(_ bands: [Int]) -> [Int] {
        (0..<BudsCommand.customBands.count).map { i in i < bands.count ? max(-10, min(10, bands[i])) : 0 }
    }
}

/// Unlimited named EQ presets with JSON import/export.
struct EQPresetLibrary: Codable, Equatable {
    enum ImportError: Error, Equatable {
        case notJSON, unsupportedFormat(String), noPresets, invalidPreset(index: Int)
    }

    static let exportFormat = "pinna-eq-presets/1"
    static let maxNameLength = 40

    private(set) var presets: [EQPreset] = []

    /// Saves a preset. A preset with the same name (ignoring case) is updated in place.
    @discardableResult
    mutating func save(name: String, bands: [Int]) -> EQPreset? {
        guard let clean = Self.cleanName(name) else { return nil }
        if let i = presets.firstIndex(where: { $0.name.caseInsensitiveCompare(clean) == .orderedSame }) {
            presets[i].bands = EQPreset.normalized(bands)
            return presets[i]
        }
        let p = EQPreset(name: clean, bands: bands)
        presets.append(p)
        return p
    }

    mutating func rename(_ id: UUID, to name: String) -> Bool {
        guard let clean = Self.cleanName(name), let i = presets.firstIndex(where: { $0.id == id }),
              !presets.contains(where: { $0.id != id && $0.name.caseInsensitiveCompare(clean) == .orderedSame }) else { return false }
        presets[i].name = clean
        return true
    }

    mutating func delete(_ id: UUID) { presets.removeAll { $0.id == id } }

    func preset(_ id: UUID) -> EQPreset? { presets.first { $0.id == id } }

    // MARK: Import / export

    private struct File: Codable {
        struct Entry: Codable { let name: String; let bands: [Int] }
        let format: String
        let presets: [Entry]
    }

    /// Portable JSON (no identifiers): `{"format": "pinna-eq-presets/1", "presets": [{"name", "bands"}]}`.
    func exportJSON(only ids: Set<UUID>? = nil) -> Data {
        let chosen = presets.filter { ids?.contains($0.id) ?? true }
        let file = File(format: Self.exportFormat, presets: chosen.map { .init(name: $0.name, bands: $0.bands) })
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return (try? encoder.encode(file)) ?? Data()
    }

    /// Validates the whole file first and imports nothing if any preset is invalid (wrong band
    /// count, a value outside −10…+10, an empty name). Name clashes get " (2)", " (3)", ….
    @discardableResult
    mutating func importJSON(_ data: Data) throws -> [EQPreset] {
        guard let file = try? JSONDecoder().decode(File.self, from: data) else { throw ImportError.notJSON }
        guard file.format == Self.exportFormat else { throw ImportError.unsupportedFormat(file.format) }
        guard !file.presets.isEmpty else { throw ImportError.noPresets }
        for (i, e) in file.presets.enumerated() {
            guard Self.cleanName(e.name) != nil, e.bands.count == BudsCommand.customBands.count,
                  e.bands.allSatisfy({ (-10...10).contains($0) }) else { throw ImportError.invalidPreset(index: i) }
        }
        var added: [EQPreset] = []
        for e in file.presets {
            let p = EQPreset(name: uniqueName(Self.cleanName(e.name)!), bands: e.bands)
            presets.append(p)
            added.append(p)
        }
        return added
    }

    private func uniqueName(_ name: String) -> String {
        func taken(_ n: String) -> Bool { presets.contains { $0.name.caseInsensitiveCompare(n) == .orderedSame } }
        guard taken(name) else { return name }
        var n = 2
        while taken("\(name) (\(n))") { n += 1 }
        return "\(name) (\(n))"
    }

    static func cleanName(_ name: String) -> String? {
        let t = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return nil }
        return String(t.prefix(maxNameLength))
    }
}

/// A/B comparison of two curves: each toggle returns the curve to send next.
struct ABComparison: Equatable {
    let a: [Int]
    let b: [Int]
    private(set) var showingA = true

    init(a: [Int], b: [Int]) {
        self.a = EQPreset.normalized(a)
        self.b = EQPreset.normalized(b)
    }

    var current: [Int] { showingA ? a : b }

    mutating func toggle() -> [Int] {
        showingA.toggle()
        return current
    }
}

/// A named set of sound settings applied together. Each field is optional: `nil` leaves that
/// setting alone. Applying only *sends* commands — over Bluetooth LE the earbuds cannot confirm
/// them, so the result is the requested state, not verified hardware state.
struct ListeningProfile: Codable, Equatable, Identifiable {
    var id: UUID
    var name: String
    var noiseMode: NoiseMode?
    var ancLevel: Int?
    var ambientLevel: Int?
    var voiceDetect: Bool?
    var sirenDetect: Bool?
    var equalizer: Int?
    var customBands: [Int]?
    var balance: Int?

    init(id: UUID = UUID(), name: String, noiseMode: NoiseMode? = nil, ancLevel: Int? = nil, ambientLevel: Int? = nil,
         voiceDetect: Bool? = nil, sirenDetect: Bool? = nil, equalizer: Int? = nil, customBands: [Int]? = nil, balance: Int? = nil) {
        self.id = id; self.name = name; self.noiseMode = noiseMode; self.ancLevel = ancLevel; self.ambientLevel = ambientLevel
        self.voiceDetect = voiceDetect; self.sirenDetect = sirenDetect; self.equalizer = equalizer
        self.customBands = customBands.map(EQPreset.normalized); self.balance = balance
    }

    /// The current requested settings, limited to what `model` supports.
    static func capture(name: String, from s: BudsSettings, model m: BudsModel) -> ListeningProfile {
        ListeningProfile(
            name: name,
            noiseMode: s.noiseMode.flatMap { m.noiseModes.contains($0) ? $0 : nil },
            ancLevel: m.has(.ancLevel) ? s.ancLevel : nil,
            ambientLevel: m.has(.ambientLevel) ? s.ambientLevel : nil,
            voiceDetect: m.has(.voiceDetect) ? s.voiceDetect : nil,
            sirenDetect: m.has(.sirenDetect) ? s.sirenDetect : nil,
            equalizer: m.has(.equalizer) ? s.equalizer : nil,
            customBands: m.has(.customEqualizer) && s.equalizer == BudsCommand.customPreset ? s.customEqualizer : nil,
            balance: m.has(.balance) ? s.balance : nil)
    }

    /// One command plus the change it makes to the requested settings once it was sent.
    struct Step {
        let command: BudsCommand
        let update: (inout BudsSettings) -> Void
    }

    /// Commands in a safe order for `model`, skipping what it does not support. Noise mode goes
    /// first: on Buds4 Pro a noise switch drops the custom EQ curve, so the curve comes after it.
    func steps(for m: BudsModel) -> [Step] {
        var out: [Step] = []
        if let mode = noiseMode, m.noiseModes.contains(mode) {
            out.append(Step(command: .noise(mode)) { $0.noiseMode = mode })
        }
        if let v = ancLevel, m.has(.ancLevel) {
            out.append(Step(command: .ancLevel(v, levels: m.ancLevels)) { $0.ancLevel = v })
        }
        if let v = ambientLevel, m.has(.ambientLevel) {
            out.append(Step(command: .ambientLevel(v, levels: m.ambientLevels)) { $0.ambientLevel = v })
        }
        if let on = voiceDetect, m.has(.voiceDetect) {
            out.append(Step(command: .voiceDetect(on)) { $0.voiceDetect = on })
        }
        if let on = sirenDetect, m.has(.sirenDetect) {
            out.append(Step(command: .sirenDetect(on)) { $0.sirenDetect = on })
        }
        if let eq = equalizer, m.has(.equalizer) {
            if eq == BudsCommand.customPreset {
                if m.has(.customEqualizer), let bands = customBands {
                    out.append(Step(command: .customEqualizer(bands)) { $0.customEqualizer = bands })
                    out.append(Step(command: .equalizer(eq)) { $0.equalizer = eq })
                }
            } else if (0..<BudsCommand.customPreset).contains(eq) {
                out.append(Step(command: .equalizer(eq)) { $0.equalizer = eq })
            }
        }
        if let v = balance, m.has(.balance) {
            out.append(Step(command: .balance(v)) { $0.balance = v })
        }
        return out
    }

    /// Sends the steps through `send` and records each one that was sent in `settings`.
    /// Returns how many were sent and how many failed (e.g. the link dropped midway).
    @discardableResult
    func apply(for m: BudsModel, to settings: inout BudsSettings, send: (BudsCommand) -> Bool) -> (sent: Int, failed: Int) {
        var sent = 0, failed = 0
        for step in steps(for: m) {
            if send(step.command) { step.update(&settings); sent += 1 } else { failed += 1 }
        }
        return (sent, failed)
    }
}
