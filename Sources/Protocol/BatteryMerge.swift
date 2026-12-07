import Foundation

/// Battery values from two sources — the Samsung broadcast (`adv`) and the
/// Battery Service of the connected earbud (`gatt`) — merged per role.
/// The newest change wins: an earbud out of the case keeps reporting the case
/// level it saw last (43 % while the open case already broadcast more, 1.8.2).
///
/// Each role (left, right, case) is independent: a channel reported unavailable
/// (> 100, e.g. `0x65` or `0xFF`) never touches the others and never replaces a
/// valid value. Values are never clamped, copied between roles or invented.
/// Every reading keeps when it was last observed, so a last-known value can be
/// told apart from a fresh one (`reading(_:now:)`).
struct BatteryMerge {
    enum Source: String { case adv, gatt }
    /// Roles as labelled by the Battery Service `2904` description.
    static let left = 0x010D, right = 0x010E, caseRole = 0x0110
    /// A reading observed within this interval counts as fresh.
    static let freshInterval: TimeInterval = 120

    /// A shown value that no source has confirmed within `freshInterval`: display it as
    /// "last known", never as current. No value means nothing to mark.
    static func isLastKnown(_ value: Int?, role: Int, fresh: Set<Int>) -> Bool {
        value != nil && !fresh.contains(role)
    }

    /// One role's merged value and how current it is.
    struct Reading: Equatable {
        let value: Int
        let source: Source
        /// When this value last changed (or first arrived).
        let changedAt: Date
        /// When the source last reported this value, even unchanged.
        let observedAt: Date
        /// Some source holding a value observed it within `freshInterval` and has
        /// not reported the role unavailable since; otherwise a last-known value.
        let isFresh: Bool
    }

    private var current: [String: Int] = [:]
    /// Kept across reconnects, so a reconnect re-reporting the same old value is not a change.
    private var lastRaw: [String: Int] = [:]
    private var changedAt: [String: Date] = [:]
    private var observedAt: [String: Date] = [:]
    /// Last time a source explicitly reported the role unavailable (> 100).
    private var unavailableAt: [String: Date] = [:]

    private static func key(_ source: Source, _ role: Int) -> String { source.rawValue + String(role) }

    mutating func set(_ source: Source, _ role: Int, _ value: Int?, now: Date = Date()) {
        guard let value, (0...100).contains(value) else { return }
        let key = Self.key(source, role)
        current[key] = value
        observedAt[key] = now
        if lastRaw[key] != value { lastRaw[key] = value; changedAt[key] = now }
    }

    /// A raw reading as received: 0...100 is a value, anything above is recorded
    /// as "unavailable" for that role only, nil (byte absent) is ignored.
    mutating func setRaw(_ source: Source, _ role: Int, _ raw: Int?, now: Date = Date()) {
        guard let raw else { return }
        if (0...100).contains(raw) { set(source, role, raw, now: now) } else { unavailableAt[Self.key(source, role)] = now }
    }

    /// Drops a source's values (GATT on disconnect); their change history stays.
    mutating func clear(_ source: Source) {
        current = current.filter { !$0.key.hasPrefix(source.rawValue) }
    }

    var hasGATT: Bool { current.keys.contains { $0.hasPrefix(Source.gatt.rawValue) } }

    /// The value one source currently holds for a role.
    func value(_ source: Source, _ role: Int) -> Int? { current[Self.key(source, role)] }

    func value(_ role: Int) -> Int? { reading(role)?.value }

    func reading(_ role: Int, now: Date = Date()) -> Reading? {
        let a = Self.key(.adv, role), g = Self.key(.gatt, role)
        let pick: (String, Source)
        switch (current[a], current[g]) {
        case (nil, nil): return nil
        case (_, nil): pick = (a, .adv)
        case (nil, _): pick = (g, .gatt)
        default:
            pick = (changedAt[a] ?? .distantPast) > (changedAt[g] ?? .distantPast) ? (a, .adv) : (g, .gatt)
        }
        let observed = observedAt[pick.0] ?? .distantPast
        // Fresh: a source that currently holds a value observed it recently and has
        // not reported the role unavailable since. A broadcast "unavailable" does not
        // make a fresh GATT reading stale, nor the other way round.
        func sourceFresh(_ k: String) -> Bool {
            guard current[k] != nil, let seen = observedAt[k] else { return false }
            return now.timeIntervalSince(seen) <= Self.freshInterval && (unavailableAt[k] ?? .distantPast) <= seen
        }
        let fresh = sourceFresh(a) || sourceFresh(g)
        return Reading(value: current[pick.0]!, source: pick.1, changedAt: changedAt[pick.0] ?? observed,
                       observedAt: observed, isFresh: fresh)
    }
}

/// Alerts once when an earbud drops to `threshold`, and again only after it
/// has been charged above `rearm` (no repeats while it hovers around 15 %).
struct LowBatteryWatch {
    var threshold = 15
    var rearm = 20
    private var fired: Set<Int> = []

    mutating func shouldAlert(_ role: Int, _ level: Int?) -> Bool {
        guard let level else { return false }
        if level > rearm { fired.remove(role); return false }
        guard level <= threshold, !fired.contains(role) else { return false }
        fired.insert(role)
        return true
    }
}
