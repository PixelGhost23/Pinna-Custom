import Foundation
import Combine

/// Persists named EQ presets and listening profiles (UserDefaults, JSON). App-wide, not per
/// model: a profile applies to whatever earbuds are connected and skips what they lack.
final class ProfileStore: ObservableObject {
    static let shared = ProfileStore()

    private static let presetsKey = "pinna.eqPresets"
    private static let profilesKey = "pinna.profiles"

    @Published private(set) var library: EQPresetLibrary
    @Published private(set) var profiles: [ListeningProfile]
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        library = defaults.data(forKey: Self.presetsKey).flatMap { try? JSONDecoder().decode(EQPresetLibrary.self, from: $0) } ?? EQPresetLibrary()
        profiles = defaults.data(forKey: Self.profilesKey).flatMap { try? JSONDecoder().decode([ListeningProfile].self, from: $0) } ?? []
    }

    // MARK: EQ presets

    @discardableResult
    func savePreset(name: String, bands: [Int]) -> EQPreset? {
        let p = library.save(name: name, bands: bands)
        persist()
        return p
    }

    func deletePreset(_ id: UUID) { library.delete(id); persist() }

    func importPresets(_ data: Data) throws -> [EQPreset] {
        let added = try library.importJSON(data)
        persist()
        return added
    }

    // MARK: Listening profiles

    func saveProfile(_ profile: ListeningProfile) {
        guard let name = EQPresetLibrary.cleanName(profile.name) else { return }
        var p = profile
        p.name = name
        if let i = profiles.firstIndex(where: { $0.id == p.id }) { profiles[i] = p } else { profiles.append(p) }
        persist()
    }

    func deleteProfile(_ id: UUID) { profiles.removeAll { $0.id == id }; persist() }

    private func persist() {
        if let d = try? JSONEncoder().encode(library) { defaults.set(d, forKey: Self.presetsKey) }
        if let d = try? JSONEncoder().encode(profiles) { defaults.set(d, forKey: Self.profilesKey) }
    }
}
