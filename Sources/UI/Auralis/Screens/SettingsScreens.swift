import SwiftUI
import UIKit

// Settings tab and its secondary screens. Devices keeps the Phase 4 picker logic (nearby list,
// "likely earbuds" filter, connect(to:), reconnect, forget). Diagnostics keeps the log, copy,
// share, anonymised share, GitHub report and "Clear saved settings". Nothing is uploaded.

struct SettingsScreen: View {
    @EnvironmentObject private var model: AuralisModel

    var body: some View {
        List {
            Section {
                NavigationLink(value: Route.devices) {
                    NavRow(icon: "earbuds", title: L("Devices"), subtitle: model.deviceTitle, value: model.phase.statusText)
                }
            }
            .auralisRow()

            Section {
                NavigationLink(value: Route.appearance) {
                    NavRow(icon: "paintbrush", title: L("Appearance"), subtitle: L("Theme, Home layout, earbud finish"))
                }
                NavigationLink(value: Route.notifications) { NavRow(icon: "bell.badge", title: L("Notifications")) }
                NavigationLink(value: Route.widgets) {
                    NavRow(icon: "square.grid.2x2", title: L("Widgets & Shortcuts"))
                }
            }
            .auralisRow()

            Section {
                ToggleRow(title: L("Developer Mode"),
                          subtitle: L("Shows the hardware lab, raw values and command details"),
                          isOn: model.developerMode) { model.developerMode = $0 }
                if model.developerMode {
                    NavigationLink(value: Route.developer) { NavRow(icon: "terminal", title: L("Developer")) }
                    NavigationLink(value: Route.lab) {
                        NavRow(icon: "flask", title: L("Hardware lab"), subtitle: L("Try every feature and report what works"))
                    }
                }
                NavigationLink(value: Route.diagnostics) { NavRow(icon: "stethoscope", title: L("Diagnostics")) }
            } footer: {
                Text(L("Diagnostics stay on this iPhone until you choose to share them."))
            }
            .auralisRow()

            Section {
                NavigationLink(value: Route.about) { NavRow(icon: "info.circle", title: L("About %@", AppInfo.name)) }
                NavigationLink(value: Route.licences) { NavRow(icon: "doc.text", title: L("Licences")) }
            }
            .auralisRow()
        }
        .auralisList()
        .navigationTitle(L("Settings"))
    }
}

// MARK: - Devices

struct DevicesScreen: View {
    @EnvironmentObject private var model: AuralisModel
    @State private var confirmForget = false

    var body: some View {
        let buds = model.buds
        List {
            Section {
                LabeledContent(L("Name"), value: buds.deviceName ?? "—")
                LabeledContent(L("Model"), value: buds.model.name)
                LabeledContent(L("Model number"), value: buds.modelNumber ?? "—")
                LabeledContent(L("Firmware"), value: buds.firmware ?? "—")
                LabeledContent(L("Status"), value: model.phase.statusText)
                LabeledContent(L("Support"), value: buds.model.verified ? L("Verified") : L("Experimental"))
            } header: {
                Text(L("Earbuds"))
            } footer: {
                if !buds.model.verified {
                    Text(L("This model has not been tested on real hardware yet. Controls use the same messages as Samsung's app, but something may not work."))
                }
            }
            .auralisRow()

            Section {
                Button { model.showAddEarbuds = true } label: { Label(L("Choose other earbuds"), systemImage: "earbuds") }
                Button { model.buds.reconnect() } label: { Label(L("Reconnect"), systemImage: "arrow.clockwise") }
                Button(role: .destructive) { confirmForget = true } label: { Label(L("Forget earbuds"), systemImage: "xmark.circle") }
            } header: {
                Text(L("Connection"))
            } footer: {
                Text(L("Pairing happens in iOS Settings › Bluetooth. Auralis then finds the earbuds by their Bluetooth LE broadcasts."))
            }
            .auralisRow()
        }
        .auralisList()
        .navigationTitle(L("Devices"))
        .navigationBarTitleDisplayMode(.inline)
        .confirmationDialog(L("Forget earbuds?"), isPresented: $confirmForget, titleVisibility: .visible) {
            Button(L("Forget"), role: .destructive) { model.buds.forget() }
        } message: {
            Text(L("The app disconnects and finds your earbuds again next time."))
        }
    }
}

/// Sheet: choose earbuds from nearby devices (the Phase 4 picker, restyled).
struct AddEarbudsSheet: View {
    @EnvironmentObject private var model: AuralisModel
    @Environment(\.dismiss) private var dismiss
    @State private var showAll = false

    var body: some View {
        let buds = model.buds
        NavigationStack {
            List {
                Section {
                    VStack(spacing: 10) {
                        Image("AuralisSymbol").resizable().scaledToFit().frame(width: 64, height: 64).accessibilityHidden(true)
                        Text(L("Choose your earbuds")).font(.title2.bold()).foregroundStyle(AuralisColor.label)
                        Text(L("Keep your earbuds near the phone with the case open or in your ears. If you renamed them, look for your name."))
                            .font(.subheadline).foregroundStyle(AuralisColor.secondaryLabel).multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                    .listRowBackground(Color.clear)
                }

                Section {
                    let list = devices
                    if list.isEmpty {
                        HStack(spacing: 12) {
                            ProgressView()
                            Text(L("Looking for nearby devices…")).foregroundStyle(AuralisColor.secondaryLabel)
                        }
                        .frame(minHeight: AuralisMetrics.rowMinHeight)
                    } else {
                        ForEach(list) { device in
                            Button { pick(device) } label: { DeviceRow(device: device, current: device.id == currentID) }
                                .buttonStyle(.plain)
                        }
                    }
                    Toggle(L("Show all devices"), isOn: $showAll).tint(AuralisColor.accent)
                } footer: {
                    Text(L("Not listed? Pair them first in iOS Settings › Bluetooth."))
                }
                .auralisRow()
            }
            .auralisList()
            .navigationTitle(L("Earbuds"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(L("Close")) { dismiss() } }
            }
            .onAppear { buds.trackNearby = true; buds.refreshNearby() }
            .onDisappear { buds.trackNearby = false }
            .task {
                while !Task.isCancelled {
                    try? await Task.sleep(nanoseconds: 3_000_000_000)
                    buds.refreshNearby()
                }
            }
        }
    }

    private var currentID: UUID? {
        let b = model.buds
        return b.state == .ready || b.state == .connecting ? b.currentDeviceID : nil
    }

    private var devices: [NearbyDevice] {
        let recent = model.buds.nearby.filter { Date().timeIntervalSince($0.lastSeen) < 30 || $0.connectedToPhone }
        return showAll ? recent : recent.filter(\.likelyBuds)
    }

    private func pick(_ device: NearbyDevice) {
        Haptics.tap()
        model.buds.connect(to: device.id)
        dismiss()
    }
}

private struct DeviceRow: View {
    let device: NearbyDevice
    let current: Bool

    var body: some View {
        HStack(spacing: 12) {
            RowIcon(systemName: device.likelyBuds ? "earbuds" : "dot.radiowaves.left.and.right")
            RowText(title: device.name, subtitle: detail)
            Spacer(minLength: 8)
            if current {
                Image(systemName: "checkmark").foregroundStyle(AuralisColor.accent).accessibilityLabel(L("Connected"))
            } else {
                SignalBars(rssi: device.rssi)
            }
        }
        .frame(minHeight: AuralisMetrics.rowMinHeight - 8)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    private var detail: String {
        if device.connectedToPhone { return L("Connected to iPhone") }
        let model = BudsModel.detect(modelNumber: nil, name: device.name)
        return model == .unknown ? (device.likelyBuds ? L("Earbuds") : L("Nearby device")) : model.name
    }
}

private struct SignalBars: View {
    let rssi: Int
    private var level: Int {
        if rssi == 0 || rssi > -60 { return 3 }
        if rssi > -75 { return 2 }
        return 1
    }
    var body: some View {
        HStack(alignment: .bottom, spacing: 2) {
            ForEach(1...3, id: \.self) { i in
                RoundedRectangle(cornerRadius: 1.5)
                    .fill(i <= level ? AuralisColor.accent : AuralisColor.switchOff)
                    .frame(width: 4, height: CGFloat(4 + i * 4))
            }
        }
        .accessibilityElement()
        .accessibilityLabel(L("Signal %ld of 3", level))
    }
}

// MARK: - Appearance

struct AppearanceScreen: View {
    @EnvironmentObject private var model: AuralisModel

    var body: some View {
        List {
            Section(L("Theme")) {
                Picker(L("Theme"), selection: $model.appearance) {
                    ForEach(AppearancePreference.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                .padding(.vertical, 4)
            }
            .auralisRow()

            Section {
                Picker(L("Earbud finish"), selection: $model.finish) {
                    ForEach(EarbudFinish.allCases) { Text($0.title).tag($0) }
                }
                HStack(spacing: 18) {
                    HardwareImage(name: model.finish.bud(left: true), height: 64)
                    HardwareImage(name: model.finish.caseImage(reported: true), height: 64)
                    HardwareImage(name: model.finish.bud(left: false), height: 64)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 6)
                .accessibilityHidden(true)
            } footer: {
                Text(L("Only changes the illustrations. Auralis can't read the colour of your earbuds."))
            }
            .auralisRow()

            Section {
                ForEach(Array(model.layout.sections.enumerated()), id: \.element) { item in
                    HomeSectionRow(card: item.element, index: item.offset, count: model.layout.sections.count)
                }
            } header: {
                Text(L("Home layout"))
            } footer: {
                Text(L("Reorder or hide sections on Home. Hidden sections stay available in their tabs."))
            }
            .auralisRow()

            Section {
                Button(L("Reset Home layout")) { model.layout.reset() }
            }
            .auralisRow()

            Section {
                LabeledContent(L("App icon"), value: L("Follows iOS"))
            } footer: {
                Text(L("The icon has light, dark and tinted versions. Choose the style in iOS: touch and hold the Home Screen, then Edit › Customize."))
            }
            .auralisRow()
        }
        .auralisList()
        .navigationTitle(L("Appearance"))
        .navigationBarTitleDisplayMode(.inline)
    }
}

private struct HomeSectionRow: View {
    @EnvironmentObject private var model: AuralisModel
    let card: HomeCard
    let index: Int
    let count: Int

    var body: some View {
        let shown = model.layout.isShown(card)
        HStack(spacing: 4) {
            Toggle(isOn: Binding(get: { shown }, set: { model.layout.setShown(card, $0) })) {
                Text(card.auralisTitle).foregroundStyle(AuralisColor.label)
            }
            .tint(AuralisColor.accent)
            arrow("chevron.up", L("Move up"), enabled: index > 0) { model.layout.move(card, up: true) }
            arrow("chevron.down", L("Move down"), enabled: index < count - 1) { model.layout.move(card, up: false) }
        }
        .accessibilityElement(children: .contain)
    }

    private func arrow(_ symbol: String, _ label: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).frame(width: AuralisMetrics.minTarget, height: AuralisMetrics.minTarget)
        }
        .buttonStyle(.borderless)
        .disabled(!enabled)
        .accessibilityLabel(label + ", " + card.auralisTitle)
    }
}

extension HomeCard {
    /// Section names in Settings › Appearance › Home layout.
    var auralisTitle: String {
        switch self {
        case .battery: return L("Battery")
        case .noise: return L("Noise control")
        case .profiles: return L("Profiles")
        case .tiles: return L("Quick controls")
        default: return title
        }
    }
}

// MARK: - Widgets & Shortcuts

struct WidgetsScreen: View {
    var body: some View {
        List {
            Section {
                NavRow(icon: "battery.75percent", title: L("Battery"), subtitle: L("Home Screen and Lock Screen"))
                NavRow(icon: "waveform", title: L("Noise control"), subtitle: L("Home Screen: switch modes without opening the app"))
                NavRow(icon: "earbuds", title: L("Earbuds"), subtitle: L("Battery and noise control together"))
            } header: {
                Text(L("Widgets"))
            } footer: {
                Text(L("Touch and hold the Home Screen, tap Edit › Add Widget and search for Auralis. Widgets show the last battery Auralis received."))
            }
            .auralisRow()

            Section {
                NavRow(icon: "switch.2", title: L("Control Center"), subtitle: L("ANC, Ambient, Adaptive and Off controls (iOS 18 and later)"))
                NavRow(icon: "lock.iphone", title: L("Live Activity"), subtitle: L("Battery on the Lock Screen while connected"))
            } header: {
                Text(L("System"))
            }
            .auralisRow()

            Section {
                Text(L("Add “Toggle noise cancelling” to Control Center (edit Control Center → Add a Control → Shortcuts), to the Action button or ask Siri. It works without opening the app."))
                    .font(.subheadline).foregroundStyle(AuralisColor.label)
            } header: {
                Text(L("Shortcuts & Siri"))
            } footer: {
                Text(L("A widget or shortcut sends the command when tapped. The earbuds don't confirm it, so Auralis shows it as sent."))
            }
            .auralisRow()
        }
        .auralisList()
        .navigationTitle(L("Widgets & Shortcuts"))
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - Developer

struct DeveloperScreen: View {
    @EnvironmentObject private var model: AuralisModel
    @State private var confirmUnverified = false

    var body: some View {
        let buds = model.buds
        let m = buds.model
        let s = model.settings
        List {
            Section {
                ToggleRow(title: L("Allow unverified commands"),
                          subtitle: L("Lets the hardware lab send experimental and lab-only tests. Each test still asks first."),
                          isOn: model.allowUnverified) { on in
                    if on { confirmUnverified = true } else { model.allowUnverified = false }
                }
            } footer: {
                Text(L("Only messages on the safety allowlist can ever be sent. Firmware, reset and factory commands are blocked."))
            }
            .auralisRow()

            Section {
                row(L("Left"), model.cell(.left).numberText)
                row(L("Right"), model.cell(.right).numberText)
                row(L("Case"), model.cell(.caseLevel).numberText)
                row(L("Battery updated"), model.batteryFooter)
                row(L("Volume (raw 0–255)"), model.volume.map(String.init) ?? "—")
                row(L("Model number"), buds.modelNumber ?? "—")
                row(L("Firmware"), buds.firmware ?? "—")
            } header: {
                Text(L("Reported by the earbuds"))
            }
            .auralisRow()

            Section {
                row(L("Noise control"), s.noiseMode?.title ?? "—")
                row(L("Equalizer"), "\(s.equalizer) · \(model.equalizerName)")
                if let bands = s.customEqualizer { row(L("Custom EQ"), bands.map(String.init).joined(separator: " ")) }
                row(L("Balance"), "\(s.balance) · \(BalanceText.text(s.balance))")
                row(L("Voice detect"), s.voiceDetect ? L("On") : L("Off"))
                if let t = s.voiceDetectTimeout { row(L("Voice detect timeout"), "\(t.seconds) s") }
                if let siren = s.sirenDetect { row(L("Siren detect"), siren ? L("On") : L("Off")) }
                row(L("Hold left / right"), "\(s.holdLeft) / \(s.holdRight)")
                row(L("Last sent"), buds.lastSendOK.map { $0.formatted(date: .omitted, time: .standard) } ?? "—")
            } header: {
                Text(L("Set by Auralis"))
            } footer: {
                Text(L("The earbuds don't report these settings to an iPhone. These are the values Auralis last sent."))
            }
            .auralisRow()

            Section {
                row(L("Established IDs"), hexList(CommandSafety.established))
                row(L("Experimental IDs"), hexList(CommandSafety.experimental))
                row(L("Blocked IDs"), "\(CommandSafety.forbidden.count)")
            } header: {
                Text(L("Command safety"))
            }
            .auralisRow()

            Section {
                ForEach(Feature.allCases.filter { m.has($0) }, id: \.self) { f in
                    HStack {
                        Text(f.rawValue).font(.footnote.monospaced()).foregroundStyle(AuralisColor.label)
                        Spacer()
                        if m.isExperimental(f) { ExperimentalLabel() }
                    }
                }
            } header: {
                Text(L("Capabilities of %@", m.name))
            }
            .auralisRow()

            Section {
                let lines = Array(buds.log.suffix(30).reversed())
                if lines.isEmpty { Text(L("Empty so far.")).font(.footnote).foregroundStyle(AuralisColor.secondaryLabel) }
                ForEach(lines) { line in
                    Text("\(line.date.formatted(date: .omitted, time: .standard))  \(line.text)")
                        .font(.caption2.monospaced()).foregroundStyle(AuralisColor.label).textSelection(.enabled)
                }
            } header: {
                Text(L("Recent log"))
            }
            .auralisRow()
        }
        .auralisList()
        .navigationTitle(L("Developer"))
        .navigationBarTitleDisplayMode(.inline)
        .alert(L("Allow unverified commands?"), isPresented: $confirmUnverified) {
            Button(L("Allow"), role: .destructive) { model.allowUnverified = true }
            Button(L("Cancel"), role: .cancel) {}
        } message: {
            Text(L("These commands are new for your earbuds and not confirmed on hardware. They stay within the safety allowlist."))
        }
    }

    private func row(_ title: String, _ value: String) -> some View {
        LabeledContent {
            Text(value).font(.footnote.monospaced()).foregroundStyle(AuralisColor.secondaryLabel)
                .multilineTextAlignment(.trailing).textSelection(.enabled)
        } label: {
            Text(title).foregroundStyle(AuralisColor.label)
        }
    }

    private func hexList(_ ids: Set<UInt8>) -> String {
        ids.sorted().map { String(format: "%02X", $0) }.joined(separator: " ")
    }
}

// MARK: - Hardware lab

/// JSON file of the lab results, for sharing.
struct LabResultsFile: Transferable {
    let data: Data
    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(exportedContentType: .json) { file in
            let url = FileManager.default.temporaryDirectory.appendingPathComponent("Auralis lab results.json")
            try file.data.write(to: url, options: .atomic)
            return SentTransferredFile(url)
        }
    }
}

/// The Phase 4 compatibility lab, restyled: one command at a time, a sent write kept apart from
/// what the tester heard, results per model and firmware, restore on leave. Experimental and
/// lab-only tests need Developer › Allow unverified commands, and they ask before sending.
struct HardwareLabScreen: View {
    @EnvironmentObject private var model: AuralisModel
    @State private var session = LabSession(key: LabDeviceKey(modelID: BudsModel.unknown.id))
    @State private var changed: Set<FeatureTest.Kind> = []
    @State private var notRestored: Set<FeatureTest.Kind> = []
    @State private var copied = false
    @State private var pendingTest: FeatureTest?
    @State private var pendingStep: String?
    @State private var confirming = false
    @State private var clearing = false

    private var buds: BudsController { model.buds }
    private var store: SettingsStore { model.store }

    private var key: LabDeviceKey {
        LabDeviceKey(modelID: buds.model.id, modelNumber: buds.modelNumber, firmware: buds.firmware)
    }

    var body: some View {
        let tests = FeatureTest.all(for: buds.model)
        let standard = tests.filter { !ConsumerCapabilities.needsUnverifiedPermission($0) }
        let lab = tests.filter { ConsumerCapabilities.needsUnverifiedPermission($0) }
        List {
            Section {
                LabeledContent(L("Model"), value: buds.model.name)
                LabeledContent(L("Firmware"), value: buds.firmware ?? "—")
                LabeledContent(L("Tested"), value: "\(session.testedCount) / \(tests.count)")
                if !buds.canControl { DisconnectedNote() }
            } footer: {
                Text(L("Tap a button, check whether the earbuds react, then mark the result. The app then sends back the settings it shows. Skip what you can't check."))
            }
            .auralisRow()

            Section(L("Tests")) {
                ForEach(standard) { test in
                    LabTestRow(test: test, session: $session, notRestored: notRestored, locked: false,
                               request: request, observe: observe, note: note)
                }
            }
            .auralisRow()

            if !lab.isEmpty {
                Section {
                    ForEach(lab) { test in
                        LabTestRow(test: test, session: $session, notRestored: notRestored,
                                   locked: !model.allowUnverified, request: request, observe: observe, note: note)
                    }
                } header: {
                    Text(L("Experimental"))
                } footer: {
                    Text(model.allowUnverified
                         ? L("New for these earbuds and not yet confirmed. A sent write only means iOS accepted it; mark what you actually hear.")
                         : L("Turn on Developer › Allow unverified commands to send these tests."))
                }
                .auralisRow()
            }

            Section {
                Button {
                    UIPasteboard.general.string = report(tests)
                    copied = true
                    Haptics.tap()
                } label: { Label(copied ? L("Copied") : L("Copy anonymized results"), systemImage: "doc.on.doc") }
                ShareLink(item: LabResultsFile(data: session.exportJSON(tests: tests, sanitize: sanitize)),
                          preview: SharePreview(L("Hardware lab"))) {
                    Label(L("Export results (JSON)"), systemImage: "square.and.arrow.up")
                }
                .disabled(session.testedCount == 0)
                if let url = AppInfo.issueURL(log: buds.logText, title: "Test: \(buds.model.name)", intro: report(tests), lines: 15) {
                    Link(destination: url) { Label(L("Send results to GitHub"), systemImage: "paperplane") }
                        .disabled(session.testedCount == 0)
                }
                Button(role: .destructive) { clearing = true } label: { Label(L("Clear results"), systemImage: "trash") }
                    .disabled(session.testedCount == 0)
            } header: {
                Text(L("Results"))
            } footer: {
                Text(L("Results are saved for this model and firmware. Exports contain the model, model number and firmware, but no earbud name or identifiers. The GitHub issue opens in your browser so you can check it before sending; it is public and includes the log."))
            }
            .auralisRow()
        }
        .auralisList()
        .navigationTitle(L("Hardware lab"))
        .navigationBarTitleDisplayMode(.inline)
        .confirmationDialog(L("Send this test?"), isPresented: $confirming, titleVisibility: .visible, presenting: pendingTest) { test in
            Button(L("Send")) {
                if let step = test.steps.first(where: { $0.label == pendingStep }) { run(step, of: test) }
            }
            Button(L("Cancel"), role: .cancel) {}
        } message: { test in
            Text(L(test.warning ?? "New for these earbuds and not yet confirmed. A sent write only means iOS accepted it; mark what you actually hear."))
        }
        .confirmationDialog(L("Clear results"), isPresented: $clearing) {
            Button(L("Clear results"), role: .destructive) {
                session.clear()
                session.save()
            }
            Button(L("Cancel"), role: .cancel) {}
        }
        .onAppear { session = LabSession.load(key) }
        .onValueChange(of: key) { new in switchKey(to: new) }
        .onDisappear { restoreAll() }
    }

    // MARK: Actions

    private func request(_ step: FeatureTest.Step, _ test: FeatureTest) {
        let needsPermission = ConsumerCapabilities.needsUnverifiedPermission(test)
        guard !needsPermission || model.allowUnverified else { return }
        if test.warning != nil || needsPermission {
            pendingTest = test
            pendingStep = step.label
            confirming = true
            return
        }
        run(step, of: test)
    }

    private func run(_ step: FeatureTest.Step, of test: FeatureTest) {
        let results = step.commands.map { buds.send($0) }
        if results.contains(true) { changed.insert(test.kind) }
        notRestored.remove(test.kind)
        session.recordWrite(test.id, step: step.label, commands: step.commands, results: results, model: buds.model)
        session.save()
        copied = false
        Haptics.tap()
    }

    private func observe(_ test: FeatureTest, _ value: LabObservation?) {
        session.observe(test.id, value)
        session.save()
        copied = false
        if value != nil, changed.contains(test.kind), restore(test.kind) { changed.remove(test.kind) }
    }

    private func note(_ test: FeatureTest, _ value: String) {
        session.setNote(test.id, value)
        session.save()
        copied = false
    }

    /// Sends what the app shows for this feature; true if nothing is left to send.
    @discardableResult
    private func restore(_ kind: FeatureTest.Kind) -> Bool {
        guard let commands = FeatureTest.restoreCommands(kind, model: buds.model, values: store.values,
                                                         customBands: store.customBands,
                                                         holdModes: (store.holdModes(left: true), store.holdModes(left: false))) else {
            notRestored.insert(kind)
            return true
        }
        return commands.reduce(true) { ok, command in buds.send(command) && ok }
    }

    private func restoreAll() {
        for kind in changed where restore(kind) { changed.remove(kind) }
    }

    /// Results recorded before the model number or firmware was known move to the full key.
    private func switchKey(to new: LabDeviceKey) {
        let old = session
        if old.key.modelID != new.modelID { changed = []; notRestored = [] }
        var next = LabSession.load(new)
        if next.records.isEmpty, !old.records.isEmpty, old.key.modelID == new.modelID,
           old.key.firmware == nil || old.key.modelNumber == nil {
            next = old
            next.key = new
            UserDefaults.standard.removeObject(forKey: old.key.storageKey)
            next.save()
        }
        session = next
    }

    private func sanitize(_ text: String) -> String {
        DiagnosticsSanitizer(identifiers: [], names: [buds.deviceName].compactMap { $0 }, tokenHexes: []).apply(text)
    }

    private func report(_ tests: [FeatureTest]) -> String {
        session.report(tests: tests, modelName: buds.model.name, sanitize: sanitize)
    }
}

private struct LabTestRow: View {
    @EnvironmentObject private var model: AuralisModel
    let test: FeatureTest
    @Binding var session: LabSession
    let notRestored: Set<FeatureTest.Kind>
    let locked: Bool
    let request: (FeatureTest.Step, FeatureTest) -> Void
    let observe: (FeatureTest, LabObservation?) -> Void
    let note: (FeatureTest, String) -> Void

    var body: some View {
        let record = session.record(test.id)
        let outcome = session.outcome(test.id)
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text(L(test.title)).font(.subheadline.weight(.semibold)).foregroundStyle(AuralisColor.label)
                if ConsumerCapabilities.needsUnverifiedPermission(test) { ExperimentalLabel() }
                Spacer()
                Text(outcome.mark).accessibilityLabel(L(outcome.title))
            }
            if let hint = test.hint { Text(L(hint)).font(.caption).foregroundStyle(AuralisColor.secondaryLabel) }
            if let warning = test.warning {
                Label(L(warning), systemImage: "exclamationmark.triangle").font(.caption).foregroundStyle(AuralisColor.experimental)
            }
            if !test.steps.isEmpty {
                HStack(spacing: 8) {
                    ForEach(test.steps, id: \.label) { step in
                        Button { request(step, test) } label: {
                            Text(L(step.label)).lineLimit(1).minimumScaleFactor(0.7)
                                .frame(maxWidth: .infinity, minHeight: 30)
                        }
                        .buttonStyle(.bordered)
                        .tint(AuralisColor.accent)
                        .disabled(!model.canControl || locked)
                    }
                }
                if let record, let write = record.write, record.observation == nil {
                    Text(write == .sent ? L("Sent “%@” – now check by ear", L(record.step ?? ""))
                                        : L("“%@” could not be sent", L(record.step ?? "")))
                        .font(.caption)
                        .foregroundStyle(write == .sent ? AuralisColor.secondaryLabel : AuralisColor.experimental)
                }
                if notRestored.contains(test.kind) {
                    Text(L("Not restored: the app doesn't know the previous value."))
                        .font(.caption).foregroundStyle(AuralisColor.experimental)
                }
                DisclosureGroup(L("Commands")) {
                    VStack(alignment: .leading, spacing: 4) {
                        ForEach(test.steps, id: \.label) { step in
                            Text(L(step.label)).font(.caption2.weight(.semibold)).padding(.top, 4)
                            ForEach(Array(step.commands.enumerated()), id: \.offset) { item in
                                Text("\(item.element.name) · \(LabSession.frameHex(item.element, model: model.budsModel))")
                                    .font(.caption2.monospaced())
                                    .foregroundStyle(AuralisColor.secondaryLabel)
                                    .textSelection(.enabled)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .font(.caption)
            }
            Picker(L("Result"), selection: Binding(get: { session.record(test.id)?.observation },
                                                   set: { observe(test, $0) })) {
                Text(L("Not checked")).tag(LabObservation?.none)
                ForEach(LabObservation.allCases) { o in
                    Text("\(o.outcome.mark) \(L(o.outcome.title))").tag(LabObservation?.some(o))
                }
            }
            .pickerStyle(.menu)
            TextField(L("Note (optional)"), text: Binding(get: { session.record(test.id)?.note ?? "" },
                                                          set: { note(test, $0) }))
                .font(.caption)
        }
        .padding(.vertical, 6)
    }
}

// MARK: - Diagnostics

/// The log plus Bluetooth LE diagnostics, built only when actually shared.
struct LogExport: Transferable {
    static var transferRepresentation: some TransferRepresentation {
        ProxyRepresentation(exporting: { (_: LogExport) in BudsController.shared.exportText })
    }
}

/// The same export with identifiers, names and broadcast tokens pseudonymised.
struct AnonymizedLogExport: Transferable {
    static var transferRepresentation: some TransferRepresentation {
        ProxyRepresentation(exporting: { (_: AnonymizedLogExport) in BudsController.shared.sanitizedExportText })
    }
}

struct DiagnosticsScreen: View {
    @EnvironmentObject private var model: AuralisModel
    @State private var copied = false
    @State private var confirmReset = false

    var body: some View {
        let buds = model.buds
        List {
            Section(L("Status")) {
                LabeledContent(L("Connection status"), value: model.phase.statusText)
                LabeledContent(L("Last sent"), value: buds.lastSendOK.map { $0.formatted(date: .omitted, time: .standard) } ?? "—")
                if let e = buds.lastError { LabeledContent(L("Error"), value: e) }
            }
            .auralisRow()

            Section {
                ShareLink(item: AnonymizedLogExport(), preview: SharePreview(L("Log"))) {
                    Label(L("Share anonymized"), systemImage: "eye.slash")
                }
                ShareLink(item: LogExport(), preview: SharePreview(L("Log"))) {
                    Label(L("Share"), systemImage: "square.and.arrow.up")
                }
                Button {
                    UIPasteboard.general.string = buds.exportText
                    copied = true
                    Haptics.tap()
                } label: { Label(copied ? L("Copied") : L("Copy"), systemImage: "doc.on.doc") }
                if let url = AppInfo.issueURL(log: buds.logText) {
                    Link(destination: url) { Label(L("Report on GitHub"), systemImage: "ladybug") }
                }
            } header: {
                Text(L("Log"))
            } footer: {
                Text(L("If something doesn't work, send this log. It only contains details about the connection to your earbuds."))
            }
            .auralisRow()

            Section {
                if buds.log.isEmpty {
                    Text(L("Empty so far.")).font(.footnote).foregroundStyle(AuralisColor.secondaryLabel)
                }
                ForEach(Array(buds.log.suffix(80).reversed())) { line in
                    Text("\(line.date.formatted(date: .omitted, time: .standard))  \(line.text)")
                        .font(.caption2.monospaced()).foregroundStyle(AuralisColor.label).textSelection(.enabled)
                }
            }
            .auralisRow()

            Section {
                Button(L("Clear saved settings"), role: .destructive) { confirmReset = true }
            }
            .auralisRow()
        }
        .auralisList()
        .navigationTitle(L("Diagnostics"))
        .navigationBarTitleDisplayMode(.inline)
        .confirmationDialog(L("Clear saved settings?"), isPresented: $confirmReset, titleVisibility: .visible) {
            Button(L("Clear"), role: .destructive) { model.store.resetStored() }
        } message: {
            Text(L("Your earbuds don't change; the app only forgets what you set last."))
        }
    }
}

// MARK: - About and licences

struct AboutScreen: View {
    var body: some View {
        List {
            Section {
                VStack(spacing: 10) {
                    Image("AuralisSymbol").resizable().scaledToFit().frame(width: 96, height: 96).accessibilityHidden(true)
                    Text(AppInfo.name).font(.largeTitle.bold()).foregroundStyle(AuralisColor.label)
                    Text(L("Version %@", AppInfo.version)).font(.subheadline).foregroundStyle(AuralisColor.secondaryLabel)
                    Text(L("An independent companion for Galaxy Buds4 Pro. “Auralis” is a working name."))
                        .font(.footnote).foregroundStyle(AuralisColor.secondaryLabel).multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .listRowBackground(Color.clear)
            }

            Section(L("What the app can do")) {
                Label(L("Control noise modes and settings"), systemImage: "slider.horizontal.3")
                Label(L("Live battery for earbuds and case"), systemImage: "battery.75percent")
                Label(L("Live volume, including swipes on the earbud"), systemImage: "speaker.wave.2")
            }
            .auralisRow()

            Section(L("What it can't do")) {
                Text(L("Samsung earbuds don't send the current noise mode, in-ear state or settings to an iPhone – they only report them to Samsung's app on Android. The app therefore shows what you last set in it."))
                    .font(.subheadline)
            }
            .auralisRow()

            Section(L("Supported models")) {
                ForEach(BudsModel.all) { m in
                    LabeledContent(m.name) {
                        Text(m.verified ? L("Verified") : L("Experimental"))
                            .foregroundStyle(m.verified ? AuralisColor.secondaryLabel : AuralisColor.experimental)
                    }
                }
            }
            .auralisRow()

            Section {
                Text(L("Auralis is an independent app. It isn't made, endorsed or supported by Samsung."))
                Text(L("Protocol: GalaxyBudsClient (timschneeb), Gadgetbridge, SamsungGalaxyBuds2Pro (msrk0320). This app is not a Samsung product."))
                Text("Based on Pinna by ZASAonSK (MIT License).")
            } header: {
                Text(L("Thanks"))
            }
            .font(.footnote)
            .foregroundStyle(AuralisColor.secondaryLabel)
            .auralisRow()
        }
        .auralisList()
        .navigationTitle(L("About"))
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct LicencesScreen: View {
    var body: some View {
        List {
            Section {
                Text(Licences.pinnaMIT).font(.caption.monospaced()).foregroundStyle(AuralisColor.label).textSelection(.enabled)
            } header: {
                Text("Pinna — MIT License")
            }
            .auralisRow()

            Section {
                Text(Licences.interTight).font(.caption).foregroundStyle(AuralisColor.label).textSelection(.enabled)
            } header: {
                Text("Inter Tight — SIL Open Font License 1.1")
            } footer: {
                Text(L("Inter Tight is used only in the Auralis wordmark artwork. The app's text uses the system font."))
            }
            .auralisRow()
        }
        .auralisList()
        .navigationTitle(L("Licences"))
        .navigationBarTitleDisplayMode(.inline)
    }
}

enum Licences {
    static let pinnaMIT = """
    MIT License

    Copyright (c) 2026 ZASAonSK

    Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:

    The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.

    THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.
    """

    static let interTight = """
    Copyright 2020 The Inter Project Authors (https://github.com/rsms/inter). Licensed under the SIL Open Font License, Version 1.1. The full licence text is in the repository at LICENSES/InterTight-OFL.txt and at https://openfontlicense.org.
    """
}
