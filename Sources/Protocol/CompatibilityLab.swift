import Foundation

// Compatibility lab (Phase 4): records, per earbud model and firmware, what the developer
// observed for each guided test. Over Bluetooth LE the earbuds never confirm a setting, so a
// successful *write* (iOS accepted the bytes) is kept apart from a confirmed *behaviour*
// (heard or seen by the tester). Pure Foundation: unit-tested, no Bluetooth, no UI.

/// What the tester observed after running a test's steps.
enum LabObservation: String, Codable, CaseIterable, Identifiable {
    case confirmed, partial, didNotWork, uncertain
    var id: String { rawValue }
    var outcome: LabOutcome { LabOutcome(rawValue: rawValue)! }
}

/// Whether the last step's commands were all handed to iOS. Says nothing about the earbuds.
enum LabWrite: String, Codable {
    case sent, failed
}

/// Shown and reported state of one test: an observation wins over the write status.
enum LabOutcome: String, CaseIterable {
    case notTested, writeFailed, writeSent, confirmed, partial, didNotWork, uncertain

    var mark: String {
        switch self {
        case .notTested: return "▫️"
        case .writeFailed: return "⚠️"
        case .writeSent: return "📤"
        case .confirmed: return "✅"
        case .partial: return "◐"
        case .didNotWork: return "❌"
        case .uncertain: return "❔"
        }
    }

    /// English localisation key.
    var title: String {
        switch self {
        case .notTested: return "Not tested"
        case .writeFailed: return "Write failed"
        case .writeSent: return "Write sent, not checked"
        case .confirmed: return "Confirmed"
        case .partial: return "Partly works"
        case .didNotWork: return "Doesn't work"
        case .uncertain: return "Uncertain"
        }
    }

    static let legend = allCases.map { "\($0.mark) \($0.title.lowercased())" }.joined(separator: ", ")
}

struct LabRecord: Codable, Equatable {
    var observation: LabObservation?
    var write: LabWrite?
    /// Label of the last step run (English key).
    var step: String?
    /// Exact frames of the last step run, spaced hex, in send order.
    var frames: [String] = []
    var note: String?
    var date: Date

    var outcome: LabOutcome {
        switch (observation, write) {
        case (.confirmed?, _): return .confirmed
        case (.partial?, _): return .partial
        case (.didNotWork?, _): return .didNotWork
        case (.uncertain?, _): return .uncertain
        case (nil, .failed?): return .writeFailed
        case (nil, .sent?): return .writeSent
        case (nil, nil): return .notTested
        }
    }
}

/// Results belong to one model, model number and firmware: a firmware update can change behaviour.
struct LabDeviceKey: Codable, Hashable {
    var modelID: String
    var modelNumber: String?
    var firmware: String?

    var storageKey: String { "pinna.lab.\(modelID).\(modelNumber ?? "-").\(firmware ?? "-")" }
}

struct LabSession: Codable, Equatable {
    static let exportFormat = "pinna-lab-results/1"

    var key: LabDeviceKey
    private(set) var records: [String: LabRecord] = [:]

    init(key: LabDeviceKey) { self.key = key }

    func record(_ testID: String) -> LabRecord? { records[testID] }
    func outcome(_ testID: String) -> LabOutcome { records[testID]?.outcome ?? .notTested }
    var testedCount: Int { records.values.filter { $0.outcome != .notTested }.count }

    /// The exact bytes `command` is sent as on `model`.
    static func frameHex(_ command: BudsCommand, model: BudsModel) -> String {
        BudsFrame.hex(FrameCodec.encode(id: command.id, payload: command.payload, legacy: model.legacyFrame))
    }

    /// Records a step's writes. `results[i]` says whether iOS accepted `commands[i]`. Running a
    /// step clears an earlier observation: what is heard now belongs to this write.
    mutating func recordWrite(_ testID: String, step: String, commands: [BudsCommand], results: [Bool],
                              model: BudsModel, now: Date = Date()) {
        var r = records[testID] ?? LabRecord(date: now)
        r.step = step
        r.frames = commands.map { Self.frameHex($0, model: model) }
        r.write = !results.isEmpty && results.count == commands.count && results.allSatisfy { $0 } ? .sent : .failed
        r.observation = nil
        r.date = now
        records[testID] = r
    }

    mutating func observe(_ testID: String, _ observation: LabObservation?, now: Date = Date()) {
        var r = records[testID] ?? LabRecord(date: now)
        r.observation = observation
        r.date = now
        records[testID] = r
        dropIfEmpty(testID)
    }

    mutating func setNote(_ testID: String, _ note: String, now: Date = Date()) {
        let t = note.trimmingCharacters(in: .whitespacesAndNewlines)
        var r = records[testID] ?? LabRecord(date: now)
        r.note = t.isEmpty ? nil : String(t.prefix(280))
        records[testID] = r
        dropIfEmpty(testID)
    }

    mutating func clear() { records = [:] }

    // MARK: Persistence (UserDefaults JSON, one entry per model, model number and firmware)

    static func load(_ key: LabDeviceKey, from defaults: UserDefaults = .standard) -> LabSession {
        defaults.data(forKey: key.storageKey).flatMap { try? JSONDecoder().decode(LabSession.self, from: $0) }
            .flatMap { $0.key == key ? $0 : nil } ?? LabSession(key: key)
    }

    func save(to defaults: UserDefaults = .standard) {
        if records.isEmpty { defaults.removeObject(forKey: key.storageKey); return }
        if let d = try? JSONEncoder().encode(self) { defaults.set(d, forKey: key.storageKey) }
    }

    private mutating func dropIfEmpty(_ testID: String) {
        if let r = records[testID], r.observation == nil, r.write == nil, r.note == nil { records[testID] = nil }
    }

    // MARK: Export

    /// Markdown report: model, model number and firmware, one line per test with the frames of
    /// the last step run. Holds no device name or identifier; `sanitize` is applied to notes.
    func report(tests: [FeatureTest], modelName: String, sanitize: (String) -> String = { $0 }) -> String {
        var lines = ["**\(modelName)** \(key.modelNumber ?? "-") fw \(key.firmware ?? "-")",
                     LabOutcome.legend,
                     "🧪 experimental: new for this model, not yet confirmed. 📤 only means iOS accepted the write.",
                     ""]
        for t in tests {
            let r = records[t.id]
            lines.append("\(r?.outcome.mark ?? LabOutcome.notTested.mark) \(t.experimental ? "🧪 " : "")\(t.title) (\(t.id))")
            if let r, !r.frames.isEmpty { lines.append("    \(r.step ?? "?"): \(r.frames.joined(separator: " | "))") }
            if let note = r?.note { lines.append("    note: \(sanitize(note))") }
        }
        return lines.joined(separator: "\n")
    }

    private struct ExportFile: Codable {
        struct Entry: Codable {
            let id: String, title: String, experimental: Bool, outcome: String
            let step: String?, frames: [String], note: String?, date: Date?
        }
        let format: String, model: String, modelNumber: String?, firmware: String?
        let results: [Entry]
    }

    /// Machine-readable export (same content as `report`).
    func exportJSON(tests: [FeatureTest], sanitize: (String) -> String = { $0 }) -> Data {
        let entries = tests.map { t -> ExportFile.Entry in
            let r = records[t.id]
            return .init(id: t.id, title: t.title, experimental: t.experimental, outcome: (r?.outcome ?? .notTested).rawValue,
                         step: r?.step, frames: r?.frames ?? [], note: r?.note.map(sanitize), date: r?.date)
        }
        let file = ExportFile(format: Self.exportFormat, model: key.modelID, modelNumber: key.modelNumber,
                              firmware: key.firmware, results: entries)
        let e = JSONEncoder()
        e.outputFormatting = [.prettyPrinted, .sortedKeys]
        e.dateEncodingStrategy = .iso8601
        return (try? e.encode(file)) ?? Data()
    }
}
