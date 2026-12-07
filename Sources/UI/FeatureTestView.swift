import SwiftUI
import UniformTypeIdentifiers

/// JSON file of the lab results, for sharing.
struct LabResultsFile: Transferable {
    let data: Data
    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(exportedContentType: .json) { file in
            let url = FileManager.default.temporaryDirectory.appendingPathComponent("Pinna lab results.json")
            try file.data.write(to: url, options: .atomic)
            return SentTransferredFile(url)
        }
    }
}

/// Compatibility lab: a guided test of every feature, one command at a time. Results are kept
/// per model, model number and firmware (`LabSession`), and a sent write is kept apart from what
/// the tester actually heard. Reported to GitHub so a model can be marked verified.
struct FeatureTestView: View {
    @EnvironmentObject private var buds: BudsController
    @EnvironmentObject private var store: SettingsStore
    @State private var session = LabSession(key: LabDeviceKey(modelID: BudsModel.unknown.id))
    /// Tests that changed something on the earbuds and weren't put back yet.
    @State private var changed: Set<FeatureTest.Kind> = []
    /// Tests whose previous value the app doesn't know, so nothing was sent back.
    @State private var notRestored: Set<FeatureTest.Kind> = []
    @State private var copied = false
    @State private var pendingTest: FeatureTest?
    @State private var pendingStep: String?
    @State private var confirming = false
    @State private var clearing = false

    private var key: LabDeviceKey {
        LabDeviceKey(modelID: buds.model.id, modelNumber: buds.modelNumber, firmware: buds.firmware)
    }

    var body: some View {
        let tests = FeatureTest.all(for: buds.model)
        let standard = tests.filter { !$0.experimental }
        let lab = tests.filter(\.experimental)
        SettingsPage(title: L("Test earbuds")) {
            GlassSection(title: buds.model.name, symbol: "checklist",
                         footer: L("Tap a button, check whether the earbuds react, then mark the result. The app then sends back the settings it shows. Skip what you can't check.")) {
                InfoRow(title: L("Tested"), value: "\(session.testedCount) / \(tests.count)")
                RowDivider()
                InfoRow(title: L("Firmware"), value: buds.firmware ?? "–")
                ForEach(standard) { test in
                    RowDivider()
                    row(test)
                }
            }
            if !lab.isEmpty {
                GlassSection(title: L("Experimental"), symbol: "flask",
                             footer: L("New for these earbuds and not yet confirmed. A sent write only means iOS accepted it; mark what you actually hear.")) {
                    ForEach(lab) { test in
                        if test.id != lab.first?.id { RowDivider() }
                        row(test)
                    }
                }
            }
            GlassSection(title: L("Results"), symbol: "paperplane",
                         footer: L("Results are saved for this model and firmware. Exports contain the model, model number and firmware, but no earbud name or identifiers.")) {
                Button {
                    UIPasteboard.general.string = report(tests)
                    copied = true
                    Haptics.tap()
                } label: {
                    Label(copied ? L("Copied") : L("Copy anonymized results"), systemImage: "doc.on.doc")
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(16)
                RowDivider()
                ShareLink(item: LabResultsFile(data: session.exportJSON(tests: tests, sanitize: sanitize)),
                          preview: SharePreview(L("Test earbuds"))) {
                    Label(L("Export results (JSON)"), systemImage: "square.and.arrow.up")
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(16)
                .disabled(session.testedCount == 0)
                RowDivider()
                Button(role: .destructive) { clearing = true } label: {
                    Label(L("Clear results"), systemImage: "trash").frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(16)
                .disabled(session.testedCount == 0)
            }
            GlassSection(title: L("Send results to GitHub"), symbol: "paperplane",
                         footer: L("The issue opens in your browser so you can check it before sending. It is public and includes the log with the name of your earbuds.")) {
                if let url = AppInfo.issueURL(log: buds.logText, title: "Test: \(buds.model.name)", intro: report(tests), lines: 15) {
                    Link(destination: url) {
                        Label(L("Send results to GitHub"), systemImage: "paperplane")
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .padding(16)
                    .disabled(session.testedCount == 0)
                }
            }
        }
        .confirmationDialog(L("Send this test?"), isPresented: $confirming, titleVisibility: .visible, presenting: pendingTest) { test in
            Button(L("Send")) {
                if let step = test.steps.first(where: { $0.label == pendingStep }) { run(step, of: test) }
            }
            Button(L("Cancel"), role: .cancel) {}
        } message: { test in
            Text(L(test.warning ?? ""))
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

    // MARK: Rows

    private func row(_ test: FeatureTest) -> some View {
        let record = session.record(test.id)
        let outcome = session.outcome(test.id)
        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text(L(test.title)).font(.subheadline.weight(.semibold))
                if test.experimental {
                    Text(L("Experimental")).font(.caption2.weight(.semibold)).foregroundStyle(.orange)
                }
                Spacer()
                Text(outcome.mark).accessibilityLabel(L(outcome.title))
            }
            if let hint = test.hint { Text(L(hint)).font(.caption).foregroundStyle(.secondary) }
            if let warning = test.warning {
                Label(L(warning), systemImage: "exclamationmark.triangle").font(.caption).foregroundStyle(.orange)
            }
            if !test.steps.isEmpty {
                HStack(spacing: 8) {
                    ForEach(test.steps, id: \.label) { step in
                        Button { request(step, of: test) } label: {
                            Text(L(step.label)).lineLimit(1).minimumScaleFactor(0.7).frame(maxWidth: .infinity)
                        }
                        .glassButton()
                        .disabled(!buds.canControl)
                    }
                }
                if let record, let write = record.write, record.observation == nil {
                    Text(write == .sent ? L("Sent “%@” – now check by ear", L(record.step ?? ""))
                                        : L("“%@” could not be sent", L(record.step ?? "")))
                        .font(.caption)
                        .foregroundStyle(write == .sent ? Color.secondary : Color.orange)
                }
                if notRestored.contains(test.kind) {
                    Text(L("Not restored: the app doesn't know the previous value."))
                        .font(.caption).foregroundStyle(.orange)
                }
                DisclosureGroup(L("Commands")) { commands(test) }.font(.caption)
            }
            HStack {
                Text(L("Result")).font(.caption).foregroundStyle(.secondary)
                Spacer()
                Picker(L("Result"), selection: observation(test)) {
                    Text(L("Not checked")).tag(LabObservation?.none)
                    ForEach(LabObservation.allCases) { o in
                        Text("\(o.outcome.mark) \(L(o.outcome.title))").tag(LabObservation?.some(o))
                    }
                }
                .pickerStyle(.menu)
            }
            TextField(L("Note (optional)"), text: note(test)).font(.caption)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }

    /// The exact frames each step sends.
    private func commands(_ test: FeatureTest) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            ForEach(test.steps, id: \.label) { step in
                Text(L(step.label)).font(.caption2.weight(.semibold)).padding(.top, 4)
                ForEach(Array(step.commands.enumerated()), id: \.offset) { _, c in
                    Text("\(c.name) · \(LabSession.frameHex(c, model: buds.model))")
                        .font(.caption2.monospaced())
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: Actions

    private func request(_ step: FeatureTest.Step, of test: FeatureTest) {
        guard test.warning == nil else {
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

    private func observation(_ test: FeatureTest) -> Binding<LabObservation?> {
        Binding(get: { session.record(test.id)?.observation }, set: { value in
            session.observe(test.id, value)
            session.save()
            copied = false
            if value != nil, changed.contains(test.kind), restore(test.kind) { changed.remove(test.kind) }
        })
    }

    private func note(_ test: FeatureTest) -> Binding<String> {
        Binding(get: { session.record(test.id)?.note ?? "" }, set: { value in
            session.setNote(test.id, value)
            session.save()
            copied = false
        })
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

    // MARK: Export

    private func sanitize(_ text: String) -> String {
        DiagnosticsSanitizer(identifiers: [], names: [buds.deviceName].compactMap { $0 }, tokenHexes: []).apply(text)
    }

    private func report(_ tests: [FeatureTest]) -> String {
        session.report(tests: tests, modelName: buds.model.name, sanitize: sanitize)
    }
}
