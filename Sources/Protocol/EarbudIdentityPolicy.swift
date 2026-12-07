import Foundation

/// When a connectable device may be remembered as the *other* earbud of the
/// chosen pair (LE Audio: one LE identity per earbud, same name).
///
/// Adoption needs the same name **and** proof of the Samsung data path:
/// either the Samsung service data in its advertisement (rule since 1.7, seen
/// on Buds3 Pro) or iOS listing it as connected to this iPhone with the data
/// path service (new: covers an earbud that never advertises that service
/// data, e.g. Buds4 Pro left earbud alone, Test 3). A same-named device
/// without either is only a *candidate*: recorded in diagnostics, never
/// connected, because a name alone could belong to someone else's earbuds.
/// Non-connectable advertisers (the battery broadcaster) are never candidates.
enum EarbudIdentityPolicy {
    enum Evidence: String, Codable {
        case dataPathServiceData
        case connectedToPhoneWithDataPath
        case leAudioServices
    }

    enum Decision: Equatable {
        case adopt(reason: String)
        case candidate(reason: String)
        case ignore
    }

    static func evaluate(name: String?, ourName: String?, isKnown: Bool, connectable: Bool,
                         evidence: Set<Evidence>) -> Decision {
        guard !isKnown, connectable, let name, let ours = ourName, !ours.isEmpty, name == ours else { return .ignore }
        if evidence.contains(.dataPathServiceData) { return .adopt(reason: "same name, Samsung data path in service data") }
        if evidence.contains(.connectedToPhoneWithDataPath) { return .adopt(reason: "same name, connected to this iPhone with the Samsung data path") }
        let le = evidence.contains(.leAudioServices) ? " (advertises LE Audio services)" : ""
        return .candidate(reason: "same name but no Samsung data path evidence\(le)")
    }
}
