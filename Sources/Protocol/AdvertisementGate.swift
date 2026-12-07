import Foundation

/// Why a Samsung advertisement did not update the displayed battery.
/// Raw values are stable: they appear in exported diagnostics.
enum AdvertisementRejection: String, Codable, CaseIterable {
    /// No earbuds chosen (after *Forget*): nearby buds must not show their battery.
    case noSelectedEarbuds
    case noManufacturerData
    case notSamsung
    /// Samsung company ID, but not the Galaxy Buds Easy Setup header.
    case otherSamsungHeader
    /// Header matches except the byte at `headerVariantIndex`, and the variant is
    /// not allowlisted for the model the frame names (e.g. `06` from a non-Buds4 Pro
    /// colour ID, or any other value). Not decoded until a capture confirms the layout.
    case unverifiedHeaderVariant
    /// Verified header, but no battery block where the decoder looks for one
    /// (advertising-only frame, or a blob of unknown length without a learned token).
    case noBatteryBlock
    /// Battery block found, but every value was above 100 (unavailable).
    case noValidBatteryValues
    /// No token learned yet and the signal was too weak to learn it from this frame.
    /// `TokenAssociation` may still learn it from GATT corroboration or consistency.
    case weakSignalBeforeTokenLearned
    /// No token learned yet and the frame's model ID names another model than the
    /// chosen earbuds: never learned from, whatever the signal strength.
    case modelMismatchBeforeTokenLearned
    /// The block's token is not the one learned for the chosen earbuds.
    case tokenMismatch
}

/// The decision `BudsController` takes on each advertisement, as a pure
/// function so it can be tested and its reasons exported. For the verified `03`
/// header and no known model, the decision is identical to Pinna 1.12.1. New:
/// the experimental Buds4 Pro header, and no token learning from another model.
enum AdvertisementGate {
    static let tokenLearnRSSI = -75

    struct Verdict {
        let header: AdvertisementDecoder.HeaderMatch
        /// Decoded block, also when the frame was rejected afterwards (token checks).
        let decoded: AdvertisedBattery?
        /// Set when the frame should be applied to the battery.
        let accepted: AdvertisedBattery?
        /// A token to learn and persist before applying `accepted`.
        let learnToken: Data?
        let rejection: AdvertisementRejection?
    }

    /// `selectedModelID`: `BudsModel.id` of the chosen earbuds, nil or "unknown" when not known.
    static func evaluate(manufacturer: Data?, hasSelection: Bool, learnedToken: Data?, rssi: Int,
                         selectedModelID: String? = nil) -> Verdict {
        func reject(_ r: AdvertisementRejection, _ h: AdvertisementDecoder.HeaderMatch, _ d: AdvertisedBattery? = nil) -> Verdict {
            Verdict(header: h, decoded: d, accepted: nil, learnToken: nil, rejection: r)
        }
        guard let data = manufacturer else { return reject(.noManufacturerData, .notSamsung) }
        let header = AdvertisementDecoder.headerMatch(data)
        guard hasSelection else { return reject(.noSelectedEarbuds, header) }
        switch header {
        case .notSamsung: return reject(.notSamsung, header)
        case .otherSamsung: return reject(.otherSamsungHeader, header)
        case .variant: return reject(.unverifiedHeaderVariant, header)
        case .verified, .buds4ProExperimental: break
        }
        let tokens = learnedToken.map { [$0] } ?? []
        guard let decoded = AdvertisementDecoder.decode(data, tokens: tokens) else { return reject(.noBatteryBlock, header) }
        guard decoded.hasBatteryValues else { return reject(.noValidBatteryValues, header, decoded) }
        if learnedToken == nil, !modelConsistent(data, selectedModelID) {
            return reject(.modelMismatchBeforeTokenLearned, header, decoded)
        }
        var effective = learnedToken
        var learn: Data?
        if learnedToken == nil, let t = decoded.token, rssi > tokenLearnRSSI {
            learn = t
            effective = t
        }
        guard decoded.token == nil || decoded.token == effective else {
            return reject(learnedToken == nil ? .weakSignalBeforeTokenLearned : .tokenMismatch, header, decoded)
        }
        return Verdict(header: header, decoded: decoded, accepted: decoded, learnToken: learn, rejection: nil)
    }

    /// False only when both the frame's model and the chosen model are known and differ.
    static func modelConsistent(_ frame: Data, _ selectedModelID: String?) -> Bool {
        guard let selected = selectedModelID, selected != BudsModel.unknown.id,
              let color = AdvertisementDecoder.modelColorID(frame) else { return true }
        let frameModel = BudsModel.detect(colorID: color).id
        return frameModel == BudsModel.unknown.id || frameModel == selected
    }
}
