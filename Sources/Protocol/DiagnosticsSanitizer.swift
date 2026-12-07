import Foundation

/// Replaces identifying values in an exported log + diagnostics text with
/// consistent pseudonyms, so captures can be shared publicly:
///
/// - iOS peripheral identifiers → `D001xxxx-…`, `D002xxxx-…` (still UUID-shaped;
///   the 4-character tags in log lines, e.g. `[9FD1]`, become `[D001]`);
/// - earbud names → `Earbuds-1`, `Earbuds-2` (plain model names are kept);
/// - 6-byte broadcast tokens (spaced hex, also inside raw frames) → `F0 00 00 00 00 01`, ….
///
/// The same input always maps to the same pseudonym within one export, so
/// relations (which identity sent what) survive. Other advertisement bytes
/// are kept as captured: their meaning is unknown and they are what the
/// captures are for.
struct DiagnosticsSanitizer {
    private(set) var identifiers: [(String, String)] = []
    private(set) var names: [(String, String)] = []
    private(set) var tokens: [(String, String)] = []

    init(identifiers: [UUID], names: [String], tokenHexes: [String]) {
        let ids = Array(Set(identifiers.map(\.uuidString))).filter { $0 != BLEDiagnostics.noPeripheral.uuidString }.sorted()
        self.identifiers = ids.enumerated().map { ($1, String(format: "%04X0000-0000-4000-8000-000000000000", 0xD000 + $0 + 1)) }
        let modelNames = Set((BudsModel.all + [.unknown]).map(\.name))
        let realNames = Array(Set(names.filter { !$0.isEmpty && !modelNames.contains($0) })).sorted()
        self.names = realNames.enumerated().map { ($1, "Earbuds-\($0 + 1)") }
        let realTokens = Array(Set(tokenHexes.map { $0.uppercased() }.filter { Self.isTokenHex($0) })).sorted()
        self.tokens = realTokens.enumerated().map { ($1, String(format: "F0 00 00 00 %02X %02X", ($0 + 1) >> 8, ($0 + 1) & 0xFF)) }
    }

    /// Builds the mapping from everything a diagnostics record and the controller know.
    init(diagnostics d: BLEDiagnostics, identifiers extraIDs: [UUID], names extraNames: [String], tokenHexes extraTokens: [String]) {
        var ids = extraIDs, names = extraNames, tokens = extraTokens
        for a in d.advertisements {
            if let id = UUID(uuidString: a.peripheral) { ids.append(id) }
            if let n = a.name { names.append(n) }
            tokens += [a.decoded?.tokenHex, a.unverifiedPreview?.tokenHex].compactMap { $0 }
        }
        for e in d.events {
            if let id = UUID(uuidString: e.peripheral) { ids.append(id) }
            if let n = e.name { names.append(n) }
        }
        self.init(identifiers: ids, names: names, tokenHexes: tokens)
    }

    func apply(_ text: String) -> String {
        var out = text
        for (real, fake) in identifiers {
            out = out.replacingOccurrences(of: real, with: fake, options: .caseInsensitive)
            out = out.replacingOccurrences(of: "[\(real.prefix(4))]", with: "[\(fake.prefix(4))]")
        }
        // Longest first, so "Galaxy Buds4 Pro (A1B2)" goes before a shorter name inside it.
        for (real, fake) in names.sorted(by: { $0.0.count > $1.0.count }) {
            out = out.replacingOccurrences(of: real, with: fake)
        }
        for (real, fake) in tokens {
            out = out.replacingOccurrences(of: real, with: fake)
        }
        return out
    }

    static func isTokenHex(_ s: String) -> Bool {
        let parts = s.split(separator: " ")
        guard parts.count == AdvertisementDecoder.tokenLength,
              parts.allSatisfy({ $0.count == 2 && UInt8($0, radix: 16) != nil }) else { return false }
        // A run of one repeated byte (00 00 00 00 00 00) would also hit unrelated
        // padding in raw frames; it identifies nothing, so it is left alone.
        return Set(parts).count > 1
    }
}
