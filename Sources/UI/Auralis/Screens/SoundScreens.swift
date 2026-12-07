import Charts
import SwiftUI
import UniformTypeIdentifiers

// Sound tab: overview, Custom EQ editor, saved presets, listening profiles, profile editor,
// ambient sound. Every value here is a *requested* setting (SettingsStore.values): the earbuds
// never report them back, so the UI says "Sent", never "Applied".

// MARK: - EQ curve

/// Smooth curve through nine gains (−10…+10), used for the small previews.
struct EQCurveShape: Shape {
    let bands: [Int]

    func path(in rect: CGRect) -> Path {
        var path = Path()
        guard bands.count > 1 else { return path }
        let points = bands.enumerated().map { i, g in
            CGPoint(x: rect.minX + rect.width * CGFloat(i) / CGFloat(bands.count - 1),
                    y: rect.midY - rect.height / 2 * CGFloat(max(-10, min(10, g))) / 10)
        }
        path.move(to: points[0])
        for i in 1..<points.count {
            let p0 = points[i - 1], p1 = points[i]
            let mid = CGPoint(x: (p0.x + p1.x) / 2, y: (p0.y + p1.y) / 2)
            path.addQuadCurve(to: mid, control: p0)
            if i == points.count - 1 { path.addQuadCurve(to: p1, control: mid) }
        }
        return path
    }
}

// MARK: - Sound overview

struct SoundScreen: View {
    @EnvironmentObject private var model: AuralisModel
    @EnvironmentObject private var router: AuralisRouter
    @State private var balance = Double(BalanceText.center)

    var body: some View {
        let m = model.budsModel
        List {
            if !model.canControl {
                Section { DisconnectedNote() }.auralisRow()
            }
            if m.has(.equalizer) {
                Section {
                    VStack(alignment: .leading, spacing: 12) {
                        EQCurveShape(bands: model.equalizerCurve)
                            .stroke(AuralisColor.accent, style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
                            .frame(height: 56)
                            .accessibilityHidden(true)
                        Text(model.equalizerName).font(.title2.weight(.semibold)).foregroundStyle(AuralisColor.label)
                        FlowLayout {
                            ForEach(Array(model.presetNames.enumerated()), id: \.offset) { i, name in
                                Chip(title: name, selected: model.settings.equalizer == i, enabled: model.canControl) {
                                    model.setEqualizer(i)
                                }
                            }
                        }
                        if ConsumerCapabilities.customEQSlotUnverified(m), model.settings.equalizer == BudsCommand.customPreset {
                            ExperimentalLabel(text: L("Experimental") + " · " + L("Custom EQ is saved on this iPhone. Sending it to Buds4 Pro is still being verified."))
                        }
                    }
                    .padding(.vertical, 8)
                } header: {
                    SectionHeader(title: L("Equalizer"), status: model.sentStatus).textCase(nil)
                }
                .auralisRow()

                if m.has(.customEqualizer) {
                    Section {
                        NavigationLink(value: Route.eqEditor(presetID: nil)) {
                            NavRow(icon: "slider.vertical.3", title: L("Custom EQ"), value: L("Edit"),
                                   experimental: ConsumerCapabilities.customEQSlotUnverified(m))
                        }
                        NavigationLink(value: Route.presets) {
                            NavRow(icon: "list.bullet", title: L("Saved presets"), value: "\(model.profiles.library.presets.count)")
                        }
                    } footer: {
                        Text(L("The curve shows the gain Auralis asks for, not what reaches your ear. Samsung doesn't publish its preset curves, so theirs are approximate."))
                    }
                    .auralisRow()
                }
            }

            Section {
                NavigationLink(value: Route.profiles) {
                    NavRow(icon: "person.2", title: L("Listening profiles"), value: model.activeProfile?.name)
                }
                if m.has(.ambientLevel) || m.has(.ambientCustomize) || m.has(.sidetone) {
                    NavigationLink(value: Route.ambient) {
                        NavRow(icon: "ear", title: L("Ambient sound"),
                               value: ConsumerCapabilities.showsAmbientLevel(m) ? LevelText.of(model.settings.ambientLevel, levels: m.ambientLevels) : nil)
                    }
                }
            } header: {
                Text(L("Listening"))
            }
            .auralisRow()

            if m.has(.balance) {
                Section {
                    HStack(spacing: 10) {
                        Text(L("L")).font(.headline).accessibilityHidden(true)
                        Slider(value: $balance, in: 0...32, step: 1) { editing in
                            if !editing { model.setBalance(Int(balance)) }
                        }
                        .disabled(!model.canControl)
                        .accessibilityLabel(L("Balance"))
                        .accessibilityValue(BalanceText.text(Int(balance)))
                        Text(L("R")).font(.headline).accessibilityHidden(true)
                    }
                    .frame(minHeight: AuralisMetrics.rowMinHeight)
                    HStack {
                        Text(BalanceText.text(Int(balance))).font(.footnote).monospacedDigit().foregroundStyle(AuralisColor.secondaryLabel)
                        Spacer()
                        Button(L("Center")) { balance = Double(BalanceText.center); model.setBalance(BalanceText.center) }
                            .disabled(!model.canControl || Int(balance) == BalanceText.center)
                    }
                } header: {
                    Text(L("Balance"))
                } footer: {
                    Text(L("If one earbud sounds quieter, move the balance towards it."))
                }
                .auralisRow()
                .onAppear { balance = Double(model.settings.balance) }
            }

            Section {
                NavRow(icon: "iphone.slash", title: L("Needs a Samsung phone"), subtitle: L("360 Audio, Auto Switch"))
            } footer: {
                Text(L("These rely on Samsung's own software, so Auralis can't offer them."))
            }
            .auralisRow()
        }
        .auralisList()
        .navigationTitle(L("Sound"))
        .onValueChange(of: model.settings.balance) { balance = Double($0) }
    }
}

// MARK: - Custom EQ editor

struct EQEditorScreen: View {
    let presetID: UUID?
    @EnvironmentObject private var model: AuralisModel
    @EnvironmentObject private var router: AuralisRouter
    @State private var bands: [Int] = Array(repeating: 0, count: EQMath.bandCount)
    @State private var selected = 4
    @State private var showingB = false
    @State private var reference = 0
    @State private var sourceName: String?
    @State private var saving = false
    @State private var name = ""
    @State private var loaded = false
    @State private var dragBand: Int?

    private var shown: [Int] { showingB ? EQMath.approximatePresetCurves[reference] : bands }

    var body: some View {
        let m = model.budsModel
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HStack(alignment: .firstTextBaseline) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(sourceName ?? L("Your curve")).font(.title3.weight(.semibold)).foregroundStyle(AuralisColor.label)
                        Text(sourceName == nil ? L("Not saved") : L("Saved preset")).font(.footnote).foregroundStyle(AuralisColor.secondaryLabel)
                    }
                    Spacer()
                    Button(L("Presets")) { router.push(.presets) }.foregroundStyle(AuralisColor.accent)
                }

                Picker(L("Compare"), selection: $showingB) {
                    Text(L("A · Your curve")).tag(false)
                    Text("B · " + model.presetNames[reference]).tag(true)
                }
                .pickerStyle(.segmented)

                chart
                bandStrip
                stepper

                VStack(alignment: .leading, spacing: 8) {
                    SectionHeader(title: L("Compare with"), actionTitle: L("Reset to flat")) {
                        bands = Array(repeating: 0, count: EQMath.bandCount)
                        showingB = false
                    }
                    FlowLayout {
                        ForEach(0..<EQMath.approximatePresetCurves.count, id: \.self) { i in
                            Chip(title: model.presetNames[i], selected: reference == i) { reference = i; showingB = true }
                        }
                    }
                }

                AuralisCard {
                    VStack(alignment: .leading, spacing: 10) {
                        Text(L("Send to earbuds")).font(.headline).foregroundStyle(AuralisColor.label)
                        if ConsumerCapabilities.customEQSlotUnverified(m) {
                            (Text(L("Experimental")).foregroundColor(AuralisColor.experimental) + Text(" · " + L("Uses the custom EQ slot, which isn't confirmed on Buds4 Pro yet. The earbuds may reset it when noise control changes, so Auralis sends it again after its own changes.")))
                                .font(.footnote).foregroundStyle(AuralisColor.secondaryLabel)
                        }
                        Button(showingB ? L("Send %@", model.presetNames[reference]) : L("Send this curve")) {
                            if showingB { model.setEqualizer(reference) } else { model.setCustomEqualizer(bands) }
                        }
                        .buttonStyle(PrimaryButtonStyle())
                        .disabled(!model.canControl)
                        if let status = model.sentStatus {
                            Text(status).font(.footnote).foregroundStyle(model.sendOutcome.isFailure ? AuralisColor.destructive : AuralisColor.secondaryLabel)
                        }
                        Text(L("A and B switch the curve you see; Send plays the one shown. Your curves are kept on this iPhone. Which slot Buds4 Pro uses is tested in the Hardware lab."))
                            .font(.footnote).foregroundStyle(AuralisColor.secondaryLabel)
                    }
                }
            }
            .padding(AuralisMetrics.margin)
        }
        .auralisScreen()
        .navigationTitle(L("Custom EQ"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .tabBar)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button(L("Save")) { name = sourceName ?? ""; saving = true }
            }
        }
        .sheet(isPresented: $saving) {
            NameSheet(title: L("Save preset"), name: $name, actionTitle: L("Save")) {
                if let saved = model.profiles.savePreset(name: name, bands: bands) {
                    sourceName = saved.name
                    model.showToast(L("Saved on this iPhone"))
                }
            }
        }
        .onAppear(perform: load)
    }

    private func load() {
        guard !loaded else { return }
        loaded = true
        if let id = presetID, let p = model.profiles.library.preset(id) {
            bands = p.bands
            sourceName = p.name
        } else {
            bands = model.store.customBands
        }
    }

    // MARK: Chart

    private var chart: some View {
        Chart {
            RuleMark(y: .value("Zero", 0))
                .foregroundStyle(AuralisColor.tertiaryLabel)
                .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 4]))
            ForEach(0..<shown.count, id: \.self) { i in
                AreaMark(x: .value("Band", i), yStart: .value("Zero", 0), yEnd: .value("Gain", shown[i]))
                    .interpolationMethod(.catmullRom)
                    .foregroundStyle(AuralisColor.accent.opacity(0.12))
                LineMark(x: .value("Band", i), y: .value("Gain", shown[i]))
                    .interpolationMethod(.catmullRom)
                    .foregroundStyle(AuralisColor.accent)
                    .lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round))
                PointMark(x: .value("Band", i), y: .value("Gain", shown[i]))
                    .foregroundStyle(AuralisColor.accent)
                    .symbolSize(i == selected && !showingB ? 160 : 60)
            }
        }
        .chartXScale(domain: -0.4...8.4)
        .chartYScale(domain: -10...10)
        .chartXAxis(.hidden)
        .chartYAxis {
            AxisMarks(position: .trailing, values: [-10, -5, 0, 5, 10]) { value in
                AxisGridLine().foregroundStyle(AuralisColor.separator)
                AxisValueLabel { if let v = value.as(Int.self) { Text(v > 0 ? "+\(v)" : "\(v)") } }
            }
        }
        .chartOverlay { proxy in
            GeometryReader { geo in
                Rectangle().fill(.clear).contentShape(Rectangle())
                    .gesture(DragGesture(minimumDistance: 0)
                        .onChanged { g in drag(g.location, proxy: proxy, geo: geo) }
                        .onEnded { _ in dragBand = nil })
            }
        }
        .frame(height: 220)
        .padding(12)
        .background(AuralisColor.cell, in: RoundedRectangle(cornerRadius: AuralisMetrics.groupRadius, style: .continuous))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(L("Equalizer curve"))
        .accessibilityValue(shown.enumerated().map { "\(BudsCommand.customBands[$0.offset]) \(EQMath.label($0.element))" }.joined(separator: ", "))
    }

    /// The point follows the finger in whole steps; nothing is sent while dragging.
    private func drag(_ location: CGPoint, proxy: ChartProxy, geo: GeometryProxy) {
        guard !showingB else { return }
        let frame = geo[proxy.plotAreaFrame]
        let x = location.x - frame.origin.x, y = location.y - frame.origin.y
        if dragBand == nil, let band: Double = proxy.value(atX: x) {
            dragBand = min(EQMath.bandCount - 1, max(0, Int(band.rounded())))
            selected = dragBand ?? selected
        }
        guard let i = dragBand, let gain: Double = proxy.value(atY: y) else { return }
        let new = EQMath.quantize(gain)
        if bands[i] != new {
            bands[i] = new
            Haptics.select()
        }
    }

    // MARK: Bands

    private var bandStrip: some View {
        HStack(spacing: 2) {
            ForEach(0..<EQMath.bandCount, id: \.self) { i in
                Button { selected = i; showingB = false } label: {
                    VStack(spacing: 2) {
                        Text(EQMath.label(shown[i])).font(.footnote.weight(.semibold)).monospacedDigit()
                        Text(BudsCommand.customBands[i]).font(.caption2).foregroundStyle(AuralisColor.secondaryLabel)
                    }
                    .foregroundStyle(AuralisColor.label)
                    .frame(maxWidth: .infinity, minHeight: AuralisMetrics.minTarget)
                    .background(i == selected && !showingB ? AuralisColor.accentSoft : Color.clear,
                                in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(L("%@ hertz", BudsCommand.customBands[i]))
                .accessibilityValue(L("%@ decibels", EQMath.label(bands[i])))
                .accessibilityAdjustableAction { direction in
                    showingB = false
                    selected = i
                    switch direction {
                    case .increment: bands[i] = min(10, bands[i] + 1)
                    case .decrement: bands[i] = max(-10, bands[i] - 1)
                    @unknown default: break
                    }
                }
            }
        }
    }

    private var stepper: some View {
        HStack {
            RoundIconButton(systemName: "minus", label: L("Lower"), enabled: !showingB && bands[selected] > -10) {
                bands[selected] -= 1; Haptics.select()
            }
            Spacer()
            VStack(spacing: 2) {
                Text(EQMath.label(shown[selected]) + " dB").font(.title2.weight(.semibold)).monospacedDigit()
                    .foregroundStyle(AuralisColor.label)
                Text("\(BudsCommand.customBands[selected]) · −10 … +10").font(.footnote).foregroundStyle(AuralisColor.secondaryLabel)
            }
            .accessibilityElement(children: .combine)
            Spacer()
            RoundIconButton(systemName: "plus", label: L("Raise"), enabled: !showingB && bands[selected] < 10) {
                bands[selected] += 1; Haptics.select()
            }
        }
    }
}

/// Short text entry in a medium sheet: Cancel leading, action trailing.
struct NameSheet: View {
    let title: String
    @Binding var name: String
    let actionTitle: String
    let action: () -> Void
    @Environment(\.dismiss) private var dismiss
    @FocusState private var focused: Bool

    var body: some View {
        NavigationStack {
            Form {
                TextField(L("Name"), text: $name)
                    .focused($focused)
                    .submitLabel(.done)
                    .onSubmit(commit)
                    .onValueChange(of: name) { if $0.count > EQPresetLibrary.maxNameLength { name = String($0.prefix(EQPresetLibrary.maxNameLength)) } }
                    .listRowBackground(AuralisColor.cell)
            }
            .scrollContentBackground(.hidden)
            .background(AuralisColor.background)
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(L("Cancel")) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(actionTitle, action: commit).disabled(EQPresetLibrary.cleanName(name) == nil)
                }
            }
            .onAppear { focused = true }
        }
        .presentationDetents([.medium])
    }

    private func commit() {
        guard EQPresetLibrary.cleanName(name) != nil else { return }
        action()
        dismiss()
    }
}

// MARK: - Saved presets

/// Portable JSON file of the user's EQ presets (`pinna-eq-presets/1`).
struct EQPresetFile: Transferable {
    let data: Data
    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(exportedContentType: .json) { file in
            let url = FileManager.default.temporaryDirectory.appendingPathComponent("Auralis EQ presets.json")
            try file.data.write(to: url, options: .atomic)
            return SentTransferredFile(url)
        }
    }
}

struct PresetsScreen: View {
    @EnvironmentObject private var model: AuralisModel
    @EnvironmentObject private var router: AuralisRouter
    @State private var importing = false
    @State private var message: String?
    @State private var renaming: EQPreset?
    @State private var newName = ""
    @State private var deleting: EQPreset?
    @State private var a: UUID?
    @State private var b: UUID?
    @State private var comparison: ABComparison?

    var body: some View {
        let presets = model.profiles.library.presets
        List {
            if presets.isEmpty {
                Section {
                    EmptyStateView(symbol: "slider.vertical.3", title: L("No saved presets"),
                                   message: L("Shape a curve in Custom EQ and save it, or import presets from Pinna."),
                                   actionTitle: L("Open Custom EQ")) { router.push(.eqEditor(presetID: nil)) }
                }
                .auralisRow()
            } else {
                Section {
                    ForEach(presets) { p in
                        HStack(spacing: 12) {
                            EQCurveShape(bands: p.bands)
                                .stroke(AuralisColor.accent, lineWidth: 2)
                                .frame(width: 56, height: 24)
                                .accessibilityHidden(true)
                            Text(p.name).foregroundStyle(AuralisColor.label)
                            Spacer()
                            Button(L("Send")) { model.setCustomEqualizer(p.bands) }
                                .buttonStyle(.borderless)
                                .foregroundStyle(AuralisColor.accent)
                                .disabled(!model.canControl)
                        }
                        .frame(minHeight: AuralisMetrics.rowMinHeight - 8)
                        .contextMenu { menu(p) }
                        .swipeActions {
                            Button(role: .destructive) { deleting = p } label: { Label(L("Delete"), systemImage: "trash") }
                            Button { newName = p.name; renaming = p } label: { Label(L("Rename"), systemImage: "pencil") }
                        }
                    }
                } header: {
                    SectionHeader(title: L("Saved presets"), status: model.sentStatus).textCase(nil)
                } footer: {
                    Text(L("Sending a preset selects the custom equalizer with that curve. Touch and hold a preset for more."))
                }
                .auralisRow()
            }

            if presets.count >= 2 {
                Section {
                    abPicker("A", $a, presets)
                    abPicker("B", $b, presets)
                    Button {
                        guard let pa = a.flatMap(model.profiles.library.preset), let pb = b.flatMap(model.profiles.library.preset) else { return }
                        if comparison == nil || comparison?.a != pa.bands || comparison?.b != pb.bands {
                            comparison = ABComparison(a: pa.bands, b: pb.bands)
                            model.setCustomEqualizer(pa.bands)
                        } else if let bands = comparison?.toggle() {
                            model.setCustomEqualizer(bands)
                        }
                    } label: {
                        Text(comparison.map { $0.showingA ? L("Playing A – switch to B") : L("Playing B – switch to A") } ?? L("Start comparing"))
                    }
                    .disabled(!model.canControl || a == nil || b == nil)
                } header: {
                    Text(L("Compare A/B"))
                } footer: {
                    Text(L("Switches between the two curves so you can hear the difference."))
                }
                .auralisRow()
            }

            Section {
                ShareLink(item: EQPresetFile(data: model.profiles.library.exportJSON()), preview: SharePreview(L("EQ presets"))) {
                    Label(L("Export all presets"), systemImage: "square.and.arrow.up")
                }
                .disabled(presets.isEmpty)
                Button { importing = true } label: { Label(L("Import presets"), systemImage: "square.and.arrow.down") }
                Button { router.push(.eqEditor(presetID: nil)) } label: { Label(L("New preset in Custom EQ"), systemImage: "plus") }
            } footer: {
                Text(message ?? L("Presets live on this iPhone and use the pinna-eq-presets/1 format, so they move between Auralis and Pinna."))
            }
            .auralisRow()
        }
        .auralisList()
        .navigationTitle(L("Saved presets"))
        .navigationBarTitleDisplayMode(.inline)
        .fileImporter(isPresented: $importing, allowedContentTypes: [.json]) { result in
            guard case .success(let url) = result else { return }
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            do {
                let added = try model.profiles.importPresets(try Data(contentsOf: url))
                message = L("Imported %ld presets", added.count)
            } catch {
                message = L("This file is not a Pinna preset file, or a preset in it is invalid. Nothing was imported.")
            }
        }
        .sheet(item: $renaming) { p in
            NameSheet(title: L("Rename"), name: $newName, actionTitle: L("Save")) { rename(p) }
        }
        .alert(L("Delete preset?"), isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }), presenting: deleting) { p in
            Button(L("Delete"), role: .destructive) { model.profiles.deletePreset(p.id) }
            Button(L("Cancel"), role: .cancel) {}
        } message: { p in
            Text(p.name)
        }
    }

    @ViewBuilder
    private func menu(_ p: EQPreset) -> some View {
        Button { router.push(.eqEditor(presetID: p.id)) } label: { Label(L("Open in Custom EQ"), systemImage: "slider.vertical.3") }
        Button { newName = p.name; renaming = p } label: { Label(L("Rename"), systemImage: "pencil") }
        ShareLink(item: EQPresetFile(data: model.profiles.library.exportJSON(only: [p.id])), preview: SharePreview(p.name)) {
            Label(L("Export"), systemImage: "square.and.arrow.up")
        }
        Button(role: .destructive) { deleting = p } label: { Label(L("Delete"), systemImage: "trash") }
    }

    /// ProfileStore has no rename, so a rename saves the curve under the new name and removes the
    /// old entry, through the existing save and delete. Refused if another preset has the name.
    private func rename(_ p: EQPreset) {
        guard let clean = EQPresetLibrary.cleanName(newName), clean != p.name else { return }
        if model.profiles.library.presets.contains(where: { $0.id != p.id && $0.name.caseInsensitiveCompare(clean) == .orderedSame }) {
            model.showToast(L("A preset with this name already exists."))
            return
        }
        if clean.caseInsensitiveCompare(p.name) == .orderedSame {
            // Only the letter case changes: save() updates the existing entry in place.
            model.profiles.savePreset(name: clean, bands: p.bands)
        } else if model.profiles.savePreset(name: clean, bands: p.bands) != nil {
            model.profiles.deletePreset(p.id)
        }
    }

    private func abPicker(_ title: String, _ selection: Binding<UUID?>, _ presets: [EQPreset]) -> some View {
        Picker(title, selection: selection) {
            Text("—").tag(UUID?.none)
            ForEach(presets) { Text($0.name).tag(UUID?.some($0.id)) }
        }
        .pickerStyle(.menu)
    }
}

// MARK: - Listening profiles

struct ProfilesScreen: View {
    @EnvironmentObject private var model: AuralisModel
    @EnvironmentObject private var router: AuralisRouter
    @State private var deleting: ListeningProfile?

    var body: some View {
        let list = model.profiles.profiles
        List {
            if list.isEmpty {
                Section {
                    EmptyStateView(symbol: "person.2", title: L("No profiles yet"),
                                   message: L("Set up your earbuds the way you like them, then save it as a profile for your commute, office or workout."),
                                   actionTitle: L("New profile from current settings")) { router.push(.profileEditor(nil)) }
                }
                .auralisRow()
            } else {
                Section {
                    ForEach(list) { p in
                        let state = model.profileState(p)
                        HStack(spacing: 12) {
                            NavigationLink(value: Route.profileEditor(p.id)) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(p.name).foregroundStyle(AuralisColor.label)
                                    Text(summary(p)).font(.footnote).foregroundStyle(AuralisColor.secondaryLabel).lineLimit(2)
                                    if state == .active {
                                        Label(L("Sent"), systemImage: "checkmark").font(.footnote).foregroundStyle(AuralisColor.accent)
                                    } else if state == .changedSinceApplied {
                                        Text(L("Changed since you applied it")).font(.footnote).foregroundStyle(AuralisColor.experimental)
                                    }
                                }
                            }
                            Button(L("Apply")) { model.applyProfile(p) }
                                .buttonStyle(.borderless)
                                .foregroundStyle(AuralisColor.accent)
                                .disabled(!model.canControl)
                        }
                        .swipeActions {
                            Button(role: .destructive) { deleting = p } label: { Label(L("Delete"), systemImage: "trash") }
                        }
                    }
                    Button { router.push(.profileEditor(nil)) } label: {
                        Label(L("New profile from current settings"), systemImage: "plus")
                    }
                } footer: {
                    Text(L("A profile sends noise control, ambient level, voice detect, EQ and balance in one tap. Profiles are stored on this iPhone."))
                }
                .auralisRow()
            }
        }
        .auralisList()
        .navigationTitle(L("Listening profiles"))
        .navigationBarTitleDisplayMode(.inline)
        .alert(L("Delete profile?"), isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }), presenting: deleting) { p in
            Button(L("Delete"), role: .destructive) {
                model.profiles.deleteProfile(p.id)
                if model.activeProfileID == p.id { model.activeProfileID = nil }
            }
            Button(L("Cancel"), role: .cancel) {}
        } message: { p in Text(p.name) }
    }

    private func summary(_ p: ListeningProfile) -> String {
        var parts: [String] = []
        if let mode = p.noiseMode { parts.append(mode.longTitle) }
        let names = model.presetNames
        if let eq = p.equalizer, names.indices.contains(eq) { parts.append(names[eq]) }
        if p.voiceDetect == true { parts.append(L("Voice detect")) }
        if p.sirenDetect == true { parts.append(L("Siren detect")) }
        if let b = p.balance, b != BalanceText.center { parts.append(BalanceText.text(b)) }
        return parts.joined(separator: " · ")
    }
}

// MARK: - Profile editor

/// Edits a profile on this iPhone. Nothing is sent until the profile is applied.
struct ProfileEditorScreen: View {
    let profileID: UUID?
    @EnvironmentObject private var model: AuralisModel
    @Environment(\.dismiss) private var dismiss
    @State private var draft = ListeningProfile(name: "")
    @State private var loaded = false
    @State private var confirmDelete = false

    var body: some View {
        let m = model.budsModel
        Form {
            Section(L("Name")) {
                TextField(L("Name"), text: $draft.name)
                    .onValueChange(of: draft.name) { if $0.count > EQPresetLibrary.maxNameLength { draft.name = String($0.prefix(EQPresetLibrary.maxNameLength)) } }
            }
            .auralisRow()

            if m.noiseModes.count > 1 {
                Section(L("Noise control")) {
                    Picker(L("Noise control"), selection: $draft.noiseMode) {
                        ForEach(NoiseMode.displayed(m.noiseModes)) { Text($0.title).tag(NoiseMode?.some($0)) }
                    }
                    .pickerStyle(.segmented)
                    if ConsumerCapabilities.showsAmbientLevel(m) {
                        LevelSteps(title: L("Ambient level"), levels: m.ambientLevels, value: draft.ambientLevel ?? model.settings.ambientLevel) {
                            draft.ambientLevel = $0
                        }
                    }
                    if ConsumerCapabilities.showsAncStrength(m) {
                        LevelSteps(title: L("Cancelling strength"), levels: m.ancLevels, value: draft.ancLevel ?? model.settings.ancLevel) {
                            draft.ancLevel = $0
                        }
                    }
                }
                .auralisRow()
            }

            if m.has(.voiceDetect) || m.has(.sirenDetect) {
                Section {
                    if m.has(.voiceDetect) {
                        ToggleRow(title: L("Voice detect"), isOn: draft.voiceDetect ?? false) { draft.voiceDetect = $0 }
                    }
                    if m.has(.sirenDetect) {
                        ToggleRow(title: L("Siren detect"), subtitle: m.isExperimental(.sirenDetect) ? L("Experimental on Buds4 Pro") : nil,
                                  isOn: draft.sirenDetect ?? false) { draft.sirenDetect = $0 }
                    }
                }
                .auralisRow()
            }

            if m.has(.equalizer) {
                Section(L("Equalizer")) {
                    FlowLayout {
                        ForEach(0..<6, id: \.self) { i in
                            Chip(title: model.presetNames[i], selected: draft.equalizer == i) {
                                draft.equalizer = i
                                draft.customBands = nil
                            }
                        }
                        if draft.equalizer == BudsCommand.customPreset, draft.customBands != nil {
                            Chip(title: L("Custom"), selected: true) {}
                        }
                    }
                    .padding(.vertical, 6)
                }
                .auralisRow()
            }

            if m.has(.balance) {
                Section {
                    HStack {
                        Text(L("L")).accessibilityHidden(true)
                        Slider(value: Binding(get: { Double(draft.balance ?? BalanceText.center) },
                                              set: { draft.balance = Int($0.rounded()) }), in: 0...32, step: 1)
                            .accessibilityLabel(L("Balance"))
                            .accessibilityValue(BalanceText.text(draft.balance ?? BalanceText.center))
                        Text(L("R")).accessibilityHidden(true)
                    }
                } header: {
                    HStack { Text(L("Balance")); Spacer(); Text(BalanceText.text(draft.balance ?? BalanceText.center)).textCase(nil) }
                }
                .auralisRow()
            }

            Section {
                Button(L("Use current earbud settings")) {
                    let captured = ListeningProfile.capture(name: draft.name, from: model.settings, model: m)
                    draft = ListeningProfile(id: draft.id, name: draft.name, noiseMode: captured.noiseMode, ancLevel: captured.ancLevel,
                                             ambientLevel: captured.ambientLevel, voiceDetect: captured.voiceDetect,
                                             sirenDetect: captured.sirenDetect, equalizer: captured.equalizer,
                                             customBands: captured.customBands, balance: captured.balance)
                }
                .foregroundStyle(AuralisColor.accent)
                if profileID != nil {
                    Button(L("Delete profile"), role: .destructive) { confirmDelete = true }
                }
            } footer: {
                Text(L("Settings these earbuds don't support are skipped when a profile is applied. Saving doesn't send anything; apply the profile to send it."))
            }
            .auralisRow()
        }
        .scrollContentBackground(.hidden)
        .background(AuralisColor.background)
        .navigationTitle(profileID == nil ? L("New profile") : L("Edit profile"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .tabBar)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button(L("Save")) {
                    model.profiles.saveProfile(draft)
                    dismiss()
                }
                .disabled(EQPresetLibrary.cleanName(draft.name) == nil)
            }
        }
        .alert(L("Delete profile?"), isPresented: $confirmDelete) {
            Button(L("Delete"), role: .destructive) {
                model.profiles.deleteProfile(draft.id)
                if model.activeProfileID == draft.id { model.activeProfileID = nil }
                dismiss()
            }
            Button(L("Cancel"), role: .cancel) {}
        }
        .onAppear(perform: load)
    }

    private func load() {
        guard !loaded else { return }
        loaded = true
        if let id = profileID, let p = model.profiles.profiles.first(where: { $0.id == id }) {
            draft = p
        } else {
            draft = ListeningProfile.capture(name: "", from: model.settings, model: model.budsModel)
        }
    }
}

// MARK: - Ambient sound

struct AmbientScreen: View {
    @EnvironmentObject private var model: AuralisModel

    var body: some View {
        let m = model.budsModel
        let a = model.store.ambientCustomization
        List {
            if !model.canControl { Section { DisconnectedNote() }.auralisRow() }
            if ConsumerCapabilities.showsAmbientLevel(m) {
                Section {
                    LevelSteps(title: L("Ambient level"), levels: m.ambientLevels, value: model.settings.ambientLevel,
                               enabled: model.canControl) { model.setAmbientLevel($0) }
                        .padding(.vertical, 6)
                } header: {
                    SectionHeader(title: L("Ambient level"), status: model.sentStatus).textCase(nil)
                } footer: {
                    Text(L("Used in Ambient and Adaptive modes."))
                }
                .auralisRow()
            }
            if m.has(.ambientCustomize) {
                Section {
                    ToggleRow(title: L("Customise ambient sound"), subtitle: L("Separate left and right levels, and tone"),
                              experimental: m.isExperimental(.ambientCustomize), isOn: a.enabled, enabled: model.canControl) { on in
                        var n = a; n.enabled = on; model.setAmbientCustomization(n)
                    }
                    if a.enabled {
                        LevelSteps(title: L("Left"), levels: AmbientCustomization.maxSide + 1, value: a.left, enabled: model.canControl) {
                            var n = a; n.left = $0; model.setAmbientCustomization(n)
                        }
                        LevelSteps(title: L("Right"), levels: AmbientCustomization.maxSide + 1, value: a.right, enabled: model.canControl) {
                            var n = a; n.right = $0; model.setAmbientCustomization(n)
                        }
                        VStack(alignment: .leading, spacing: 8) {
                            Text(L("Tone")).font(.subheadline.weight(.semibold))
                            Picker(L("Tone"), selection: Binding(get: { a.tone }, set: { var n = a; n.tone = $0; model.setAmbientCustomization(n) })) {
                                ForEach(0...AmbientCustomization.maxTone, id: \.self) { Text(toneName($0)).tag($0) }
                            }
                            .pickerStyle(.segmented)
                            .disabled(!model.canControl)
                        }
                        .padding(.vertical, 4)
                    }
                } footer: {
                    Text(L("Customisation has worked in testing but isn't confirmed on every firmware. If you hear no change, turn it off."))
                }
                .auralisRow()
            }
            if m.has(.sidetone) {
                Section {
                    ToggleRow(title: L("Ambient sound during calls"), subtitle: L("Hear your own voice on calls"),
                              isOn: model.settings.sidetone, enabled: model.canControl) { model.setSidetone($0) }
                }
                .auralisRow()
            }
        }
        .auralisList()
        .navigationTitle(L("Ambient sound"))
        .navigationBarTitleDisplayMode(.inline)
    }

    private func toneName(_ i: Int) -> String {
        [L("Softest"), L("Soft"), L("Neutral"), L("Clear"), L("Clearest")][min(max(i, 0), 4)]
    }
}
