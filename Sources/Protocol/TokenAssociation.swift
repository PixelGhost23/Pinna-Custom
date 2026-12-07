import Foundation

/// Decides whether a Samsung battery broadcast whose token is not learned yet
/// belongs to the chosen earbuds, when the signal is too weak for the
/// immediate rule (`AdvertisementGate.tokenLearnRSSI`). On Buds4 Pro the
/// broadcast comes from a separate, non-connectable peripheral, so its
/// identifier cannot be tied to the control link; only its content can.
///
/// A token is learned when exactly one candidate is supported by evidence:
/// 1. **GATT corroboration:** its case level and at least one earbud level
///    equal the values the connected earbud reports over the Battery Service; or
/// 2. **Consistency:** with a known model, it is the only candidate token of
///    that model seen for `window`, observed at least `minObservations` times
///    over at least `minSpan` with an average signal of at least `minAverageRSSI`.
/// Two or more plausible candidates are ambiguous: nothing is learned.
struct TokenAssociation {
    static let window: TimeInterval = 120
    static let minObservations = 8
    static let minSpan: TimeInterval = 20
    static let minAverageRSSI = -90

    enum Decision: Equatable {
        case learn(Data, reason: String)
        case wait(String)
        case ambiguous(Int)
    }

    /// Levels currently reported over GATT by the connected earbud.
    struct GATTLevels: Equatable {
        var caseLevel: Int?
        var left: Int?
        var right: Int?
    }

    private struct Candidate {
        var first: Date
        var last: Date
        var count: Int
        var rssiSum: Int
        var corroboratedAt: Date?
    }

    private var candidates: [Data: Candidate] = [:]

    /// - Parameters:
    ///   - modelMatches: the frame's model ID equals the chosen earbuds' known model.
    mutating func observe(token: Data, rssi: Int, modelMatches: Bool, caseLevel: Int?, left: Int?, right: Int?,
                          gatt: GATTLevels, now: Date = Date()) -> Decision {
        candidates = candidates.filter { now.timeIntervalSince($0.value.last) <= Self.window }
        var c = candidates[token] ?? Candidate(first: now, last: now, count: 0, rssiSum: 0, corroboratedAt: nil)
        c.last = now
        c.count += 1
        c.rssiSum += rssi
        if Self.corroborates(caseLevel: caseLevel, left: left, right: right, gatt: gatt) { c.corroboratedAt = now }
        candidates[token] = c

        let corroborated = candidates.filter { $0.value.corroboratedAt.map { now.timeIntervalSince($0) <= Self.window } ?? false }
        if corroborated.count > 1 { return .ambiguous(corroborated.count) }
        if corroborated.count == 1 {
            return corroborated.keys.first == token ? .learn(token, reason: "matches the connected earbud's GATT battery")
                                                    : .wait("another token is corroborated by GATT")
        }
        if candidates.count > 1 { return .ambiguous(candidates.count) }
        guard modelMatches else { return .wait("model not confirmed; waiting for GATT corroboration") }
        guard c.count >= Self.minObservations, now.timeIntervalSince(c.first) >= Self.minSpan else {
            return .wait("consistent observations \(c.count)/\(Self.minObservations)")
        }
        guard c.rssiSum / c.count >= Self.minAverageRSSI else { return .wait("signal too weak on average") }
        return .learn(token, reason: "only \(c.count) consistent observations of the chosen model in \(Int(now.timeIntervalSince(c.first))) s")
    }

    /// The case and at least one earbud equal their GATT values (both valid).
    static func corroborates(caseLevel: Int?, left: Int?, right: Int?, gatt: GATTLevels) -> Bool {
        guard let c = caseLevel, let g = gatt.caseLevel, c == g else { return false }
        let leftMatch = left != nil && left == gatt.left
        let rightMatch = right != nil && right == gatt.right
        return leftMatch || rightMatch
    }

    mutating func reset() { candidates.removeAll() }
    var candidateCount: Int { candidates.count }
}
