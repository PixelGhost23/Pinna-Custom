import Foundation

/// In-memory record of what the earbuds really sent over Bluetooth LE, for
/// exporting with the log: raw advertisements with the gate's verdict, Battery
/// Service instances with their `2904` descriptions and raw values, and the
/// peripheral identities involved, all timestamped.
///
/// Nothing here feeds the displayed battery. It exists so that layout questions
/// (e.g. the Buds4 Pro header byte `06`, or which Battery Service instances
/// each earbud exposes) can be answered from captures instead of guesses.
/// Not persisted: it starts empty each time the app launches.
struct BLEDiagnostics {
    struct Reading: Codable, Equatable {
        let caseLevel: Int?
        let a: Int?
        let b: Int?
        let rawValuesHex: String
        let statusHex: String?
        let tokenHex: String?
        let suffixHex: String
        let frameLength: Int

        init(_ d: AdvertisedBattery) {
            caseLevel = d.caseLevel; a = d.a; b = d.b
            rawValuesHex = BLEDiagnostics.hex(d.rawValues)
            statusHex = d.status.map { String(format: "%02X", $0) }
            tokenHex = d.token.map { BLEDiagnostics.hex([UInt8]($0)) }
            suffixHex = BLEDiagnostics.hex(d.suffix)
            frameLength = d.frameLength
        }
    }

    /// One distinct advertisement (same sender, bytes and verdict), with how
    /// often and when it was seen. Samsung buds repeat frames many times a second.
    struct Advertisement: Codable, Equatable {
        var firstSeen: Date
        var lastSeen: Date
        var count: Int
        let peripheral: String
        var name: String?
        var rssi: Int
        var connectable: Bool?
        let header: String
        let verdict: String
        let manufacturerHex: String
        let serviceData: [String: String]
        let serviceUUIDs: [String]
        let decoded: Reading?
        /// Only for an unverified header variant: the values the *Buds3 Pro*
        /// layout would give. A hypothesis to check against reality, never shown.
        let unverifiedPreview: Reading?
    }

    struct Event: Codable, Equatable {
        enum Kind: String, Codable {
            case connecting, connected, disconnected, connectFailed, restored, otherEarbudFound
            case services, batteryCharacteristic, presentationFormat, batteryValue, notifyState
            case deviceInfo, error
            /// Token association decisions for the battery broadcast (`TokenAssociation`).
            case association
            /// A connectable device that may be the other earbud, and why it was or was not adopted.
            case earbudCandidate
        }
        let time: Date
        let peripheral: String
        let name: String?
        let kind: Kind
        /// Which Battery Service instance, e.g. `180F#1` (order of discovery on that peripheral).
        var instance: String?
        /// `left` / `right` / `case`, `unmapped 0x…` or `unlabelled`.
        var role: String?
        var hex: String?
        var detail: String?
    }

    struct Context: Codable, Equatable {
        var app: String
        var model: String
        var modelNumber: String?
        var firmware: String?
        var learnedTokenHex: String?
        var knownIdentities: [String]
        var currentPeripheral: String?
    }

    struct Export: Codable {
        let format: String
        let generatedAt: Date
        let note: String
        let context: Context
        let advertisements: [Advertisement]
        let events: [Event]
    }

    /// Placeholder identifier for events that belong to no peripheral.
    static let noPeripheral = UUID(uuidString: "00000000-0000-0000-0000-000000000000")!
    static let maxAdvertisements = 300
    static let maxEvents = 1000

    private(set) var advertisements: [Advertisement] = []
    private var index: [String: Int] = [:]
    private(set) var events: [Event] = []
    /// Distinct advertisements dropped because the table was full.
    private(set) var droppedAdvertisements = 0

    // MARK: Recording

    mutating func recordAdvertisement(peripheral: UUID, name: String?, rssi: Int, connectable: Bool?,
                                      manufacturer: Data?, serviceData: [String: Data], serviceUUIDs: [String],
                                      verdict: AdvertisementGate.Verdict, learnedToken: Data?, now: Date = Date()) {
        let mHex = manufacturer.map { Self.hex([UInt8]($0)) } ?? ""
        let verdictText = verdict.rejection?.rawValue ?? "accepted"
        let key = peripheral.uuidString + "|" + mHex + "|" + verdictText
        if let i = index[key] {
            advertisements[i].lastSeen = now
            advertisements[i].count += 1
            advertisements[i].rssi = rssi
            if let name { advertisements[i].name = name }
            return
        }
        guard advertisements.count < Self.maxAdvertisements else { droppedAdvertisements += 1; return }
        var preview: Reading?
        if case .variant = verdict.header, let m = manufacturer {
            let tokens = learnedToken.map { [$0] } ?? []
            preview = AdvertisementDecoder.unverifiedVariantPreview(m, tokens: tokens).map(Reading.init)
        }
        let record = Advertisement(
            firstSeen: now, lastSeen: now, count: 1, peripheral: peripheral.uuidString, name: name, rssi: rssi,
            connectable: connectable, header: Self.describe(verdict.header), verdict: verdictText,
            manufacturerHex: mHex,
            serviceData: serviceData.mapValues { Self.hex([UInt8]($0)) },
            serviceUUIDs: serviceUUIDs.sorted(),
            decoded: verdict.decoded.map(Reading.init),
            unverifiedPreview: preview)
        index[key] = advertisements.count
        advertisements.append(record)
    }

    mutating func record(_ kind: Event.Kind, peripheral: UUID, name: String?, instance: String? = nil,
                         role: String? = nil, bytes: Data? = nil, detail: String? = nil, now: Date = Date()) {
        events.append(Event(time: now, peripheral: peripheral.uuidString, name: name, kind: kind,
                            instance: instance, role: role, hex: bytes.map { Self.hex([UInt8]($0)) }, detail: detail))
        if events.count > Self.maxEvents { events.removeFirst(events.count - Self.maxEvents) }
    }

    mutating func clear() { self = BLEDiagnostics() }

    // MARK: Interpretation helpers

    /// `2904` Characteristic Presentation Format: format, exponent, unit (2),
    /// namespace, description (2, little-endian). Returns (namespace, description).
    static func presentationFormat(_ data: Data) -> (namespace: UInt8, description: Int)? {
        let b = [UInt8](data)
        guard b.count >= 7 else { return nil }
        return (b[4], Int(b[5]) | (Int(b[6]) << 8))
    }

    /// Battery role name for a `2904` description, or `unmapped 0x…` for one
    /// `BatteryMerge` does not display.
    static func roleName(_ role: Int?) -> String {
        guard let role else { return "unlabelled" }
        switch role {
        case BatteryMerge.left: return "left"
        case BatteryMerge.right: return "right"
        case BatteryMerge.caseRole: return "case"
        default: return String(format: "unmapped 0x%04X", role)
        }
    }

    static func describe(_ h: AdvertisementDecoder.HeaderMatch) -> String {
        switch h {
        case .verified: return "verified"
        case .buds4ProExperimental: return "buds4pro 06 (experimental)"
        case .variant(let v): return String(format: "variant %02X", v)
        case .otherSamsung: return "otherSamsung"
        case .notSamsung: return "notSamsung"
        }
    }

    static func hex(_ b: [UInt8]) -> String { b.map { String(format: "%02X", $0) }.joined(separator: " ") }

    // MARK: Export

    func export(context: Context, now: Date = Date()) -> Export {
        Export(format: "pinna-ble-diagnostics/1", generatedAt: now,
               note: "Raw Bluetooth LE data seen by Pinna since launch. Contains the earbuds' name and iOS-local identifiers. "
                   + "unverifiedPreview values are a hypothesis (Buds3 Pro layout) and were never displayed."
                   + (droppedAdvertisements > 0 ? " \(droppedAdvertisements) further distinct advertisements were not kept." : ""),
               context: context, advertisements: advertisements, events: events)
    }

    func json(context: Context, now: Date = Date()) -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        f.timeZone = TimeZone(identifier: "UTC")
        encoder.dateEncodingStrategy = .custom { date, enc in
            var c = enc.singleValueContainer()
            try c.encode(f.string(from: date))
        }
        guard let data = try? encoder.encode(export(context: context, now: now)) else { return "{}" }
        return String(decoding: data, as: UTF8.self)
    }
}
