import SwiftUI
import UniformTypeIdentifiers

// MARK: - Listening profiles

/// Named sets of sound settings applied in one tap. A profile only sends settings: the earbuds
/// cannot confirm them over Bluetooth LE, so the app shows what was sent.
struct ProfilesView: View {
    @EnvironmentObject private var buds: BudsController
    @EnvironmentObject private var store: SettingsStore
    @ObservedObject private var profiles = ProfileStore.shared
    @State private var naming = false
    @State private var name = ""
    @State private var lastResult: String?

    var body: some View {
        SettingsPage(title: L("Listening profiles")) {
            GlassSection(title: L("Listening profiles"), symbol: "person.crop.circle.badge.checkmark",
                         footer: L("A profile only sends settings. The earbuds can't confirm them, so the app shows what was sent.")) {
                if profiles.profiles.isEmpty {
                    Text(L("No profiles yet"))
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(16)
                }
                ForEach(profiles.profiles) { p in
                    if p.id != profiles.profiles.first?.id { RowDivider() }
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(p.name)
                            Text(summary(p)).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                        }
                        Spacer()
                        Button(L("Apply")) { apply(p) }
                            .glassButton()
                            .disabled(!buds.canControl)
                        Menu {
                            Button(role: .destructive) { profiles.deleteProfile(p.id) } label: {
                                Label(L("Delete"), systemImage: "trash")
                            }
                        } label: { Image(systemName: "ellipsis.circle").padding(.leading, 4) }
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                }
                RowDivider()
                Button {
                    name = ""
                    naming = true
                } label: {
                    Label(L("Save current settings as profile"), systemImage: "plus.circle")
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(16)
            }
            if let lastResult {
                Text(lastResult).font(.footnote).foregroundStyle(.secondary).padding(.horizontal, 8)
            }
        }
        .alert(L("Save current settings as profile"), isPresented: $naming) {
            TextField(L("Name"), text: $name)
            Button(L("Save")) {
                profiles.saveProfile(.capture(name: name, from: store.values, model: buds.model))
            }
            Button(L("Cancel"), role: .cancel) {}
        }
    }

    private func apply(_ p: ListeningProfile) {
        let total = p.steps(for: buds.model).count
        let r = store.applyProfile(p)
        lastResult = L("Sent %ld of %ld settings", r.sent, total)
    }

    private func summary(_ p: ListeningProfile) -> String {
        var parts: [String] = []
        if let mode = p.noiseMode { parts.append(mode.title) }
        if let eq = p.equalizer, eq < EqualizerPresets.list(for: buds.model).count {
            parts.append(EqualizerPresets.list(for: buds.model)[eq].0)
        }
        if p.voiceDetect == true { parts.append(L("Voice detect")) }
        if p.sirenDetect == true { parts.append(L("Siren detect")) }
        return parts.joined(separator: " · ")
    }
}

// MARK: - EQ presets

/// Portable JSON file of the user's EQ presets.
struct EQPresetFile: Transferable {
    let data: Data
    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(exportedContentType: .json) { file in
            let url = FileManager.default.temporaryDirectory.appendingPathComponent("Pinna EQ presets.json")
            try file.data.write(to: url, options: .atomic)
            return SentTransferredFile(url)
        }
    }
}

/// Unlimited named custom EQ curves: save, apply, compare A/B, export and import.
struct EQPresetsView: View {
    @EnvironmentObject private var buds: BudsController
    @EnvironmentObject private var store: SettingsStore
    @ObservedObject private var profiles = ProfileStore.shared
    @State private var naming = false
    @State private var name = ""
    @State private var importing = false
    @State private var message: String?
    @State private var a: UUID?
    @State private var b: UUID?
    @State private var comparison: ABComparison?

    var body: some View {
        let presets = profiles.library.presets
        SettingsPage(title: L("EQ presets")) {
            GlassSection(title: L("EQ presets"), symbol: "slider.horizontal.3",
                         footer: L("Applying a preset selects the custom equalizer with that curve.")) {
                ForEach(presets) { p in
                    if p.id != presets.first?.id { RowDivider() }
                    HStack {
                        Text(p.name)
                        Spacer()
                        Button(L("Apply")) { store.setCustomEqualizer(p.bands) }
                            .glassButton()
                            .disabled(!buds.canControl)
                        Menu {
                            Button(role: .destructive) { profiles.deletePreset(p.id) } label: { Label(L("Delete"), systemImage: "trash") }
                        } label: { Image(systemName: "ellipsis.circle").padding(.leading, 4) }
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                }
                if !presets.isEmpty { RowDivider() }
                Button {
                    name = ""
                    naming = true
                } label: {
                    Label(L("Save current curve as preset"), systemImage: "plus.circle").frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(16)
            }
            if presets.count >= 2 {
                GlassSection(title: L("Compare A/B"), symbol: "arrow.left.arrow.right",
                             footer: L("Switches between the two curves so you can hear the difference.")) {
                    picker("A", $a, presets)
                    RowDivider()
                    picker("B", $b, presets)
                    RowDivider()
                    Button {
                        guard let pa = a.flatMap(profiles.library.preset), let pb = b.flatMap(profiles.library.preset) else { return }
                        if comparison == nil || comparison?.a != pa.bands || comparison?.b != pb.bands {
                            comparison = ABComparison(a: pa.bands, b: pb.bands)
                            store.setCustomEqualizer(pa.bands)
                        } else if let bands = comparison?.toggle() {
                            store.setCustomEqualizer(bands)
                        }
                    } label: {
                        Label(comparison.map { $0.showingA ? L("Playing A – switch to B") : L("Playing B – switch to A") } ?? L("Start comparing"),
                              systemImage: "arrow.left.arrow.right")
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .padding(16)
                    .disabled(!buds.canControl || a == nil || b == nil)
                }
            }
            GlassSection(title: L("Share"), symbol: "square.and.arrow.up") {
                ShareLink(item: EQPresetFile(data: profiles.library.exportJSON()), preview: SharePreview(L("EQ presets"))) {
                    Label(L("Export presets"), systemImage: "square.and.arrow.up").frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(16)
                .disabled(presets.isEmpty)
                RowDivider()
                Button { importing = true } label: {
                    Label(L("Import presets"), systemImage: "square.and.arrow.down").frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(16)
            }
            if let message { Text(message).font(.footnote).foregroundStyle(.secondary).padding(.horizontal, 8) }
        }
        .alert(L("Save current curve as preset"), isPresented: $naming) {
            TextField(L("Name"), text: $name)
            Button(L("Save")) { profiles.savePreset(name: name, bands: store.customBands) }
            Button(L("Cancel"), role: .cancel) {}
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.json]) { result in
            guard case .success(let url) = result else { return }
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            do {
                let added = try profiles.importPresets(try Data(contentsOf: url))
                message = L("Imported %ld presets", added.count)
            } catch {
                message = L("This file is not a Pinna preset file, or a preset in it is invalid. Nothing was imported.")
            }
        }
    }

    private func picker(_ title: String, _ selection: Binding<UUID?>, _ presets: [EQPreset]) -> some View {
        HStack {
            Text(title).font(.headline)
            Spacer()
            Picker(title, selection: selection) {
                Text("–").tag(UUID?.none)
                ForEach(presets) { Text($0.name).tag(UUID?.some($0.id)) }
            }
            .pickerStyle(.menu)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
    }
}
