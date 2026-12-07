import SwiftUI

// Controls tab: overview, noise control, earbud gestures, find earbuds. Every row is gated by
// `BudsModel.has(_:)`, so other Galaxy Buds models keep the controls they have. The Buds4 Pro
// 12-byte touch layout, swipe and head gestures are not offered here (Developer › Hardware lab).

struct ControlsScreen: View {
    @EnvironmentObject private var model: AuralisModel

    var body: some View {
        let m = model.budsModel
        let s = model.settings
        List {
            if !model.canControl { Section { DisconnectedNote() }.auralisRow() }

            Section {
                if m.has(.touchLock) || m.has(.touchHold) || m.has(.lighting) {
                    NavigationLink(value: Route.gestures) {
                        NavRow(icon: "hand.tap", title: L("Earbud gestures"), subtitle: gestureSummary)
                    }
                }
                if m.noiseModes.count > 1 {
                    NavigationLink(value: Route.noiseSettings) {
                        NavRow(icon: "circle.circle", asset: (s.noiseMode ?? .anc).glyph, title: L("Noise control"),
                               subtitle: s.noiseMode?.longTitle ?? L("Not set from Auralis yet"))
                    }
                }
                if m.has(.findMyBuds) {
                    NavigationLink(value: Route.find) { NavRow(icon: "location.viewfinder", title: L("Find earbuds")) }
                }
            } header: {
                SectionHeader(title: L("Controls"), status: model.sentStatus).textCase(nil)
            }
            .auralisRow()

            if m.has(.inEarDetection) || m.has(.ancOneEarbud) {
                Section {
                    if m.has(.inEarDetection) {
                        ToggleRow(title: L("Pause when removed"), subtitle: L("Media pauses when you take an earbud out"),
                                  isOn: s.pauseMediaOnRemove, enabled: model.canControl) { model.setPauseMedia($0) }
                        ToggleRow(title: L("Calls go to earbuds"), subtitle: L("When you put them in during a call"),
                                  isOn: s.inEarCalls, enabled: model.canControl) { model.setInEarCalls($0) }
                    }
                    if m.has(.ancOneEarbud) {
                        ToggleRow(title: L("Noise cancelling with one earbud"), isOn: s.ancOneEarbud, enabled: model.canControl) {
                            model.setAncOneEarbud($0)
                        }
                    }
                } header: {
                    Text(L("Wearing"))
                } footer: {
                    Text(L("The earbuds handle these themselves. Auralis can't see whether they're in your ears."))
                }
                .auralisRow()
            }

            if m.has(.sidetone) {
                Section(L("Calls")) {
                    ToggleRow(title: L("Ambient sound during calls"), subtitle: L("Hear your own voice on calls"),
                              isOn: s.sidetone, enabled: model.canControl) { model.setSidetone($0) }
                }
                .auralisRow()
            }

            if m.has(.seamless) || m.has(.gamingMode) {
                Section(L("Connection")) {
                    if m.has(.seamless) {
                        ToggleRow(title: L("Seamless connection"), subtitle: L("Lets the earbuds move between your devices"),
                                  isOn: s.seamless, enabled: model.canControl) { model.setSeamless($0) }
                    }
                    if m.has(.gamingMode) {
                        ToggleRow(title: L("Game mode"), subtitle: L("Lower latency needs a Samsung phone, so you may notice no change on iPhone"),
                                  isOn: s.gamingMode, enabled: model.canControl) { model.setGamingMode($0) }
                    }
                }
                .auralisRow()
            }

            if m.has(.edgeVolume) || m.has(.neckStretch) {
                Section(L("More")) {
                    if m.has(.edgeVolume) {
                        ToggleRow(title: L("Double-tap edge for volume"), isOn: s.edgeVolume, enabled: model.canControl) { model.setEdgeVolume($0) }
                    }
                    if m.has(.neckStretch) {
                        ToggleRow(title: L("Neck stretch reminder"), subtitle: L("Reminds you when your head has been tilted down for a long time"),
                                  isOn: s.neckStretch, enabled: model.canControl) { model.setNeckStretch($0) }
                    }
                }
                .auralisRow()
            }

            Section {
                NavRow(icon: "iphone.slash", title: L("Not available on iPhone"), subtitle: L("Ear tip fit test, head gestures"))
            } footer: {
                Text(L("The fit test needs a Bluetooth connection type that iOS apps can't use. Head gestures need a Samsung phone."))
            }
            .auralisRow()
        }
        .auralisList()
        .navigationTitle(L("Controls"))
    }

    private var gestureSummary: String? {
        let m = model.budsModel
        let s = model.settings
        if m.has(.touchLock), !s.touch.enabled { return L("Pinch gestures off") }
        guard m.has(.touchHold) else { return nil }
        let left = HoldAction(rawValue: s.holdLeft)?.title ?? "—"
        return L("Pinch and hold: %@", left)
    }
}

// MARK: - Noise control

struct NoiseSettingsScreen: View {
    @EnvironmentObject private var model: AuralisModel

    var body: some View {
        let m = model.budsModel
        let s = model.settings
        List {
            if !model.canControl { Section { DisconnectedNote() }.auralisRow() }
            Section {
                ForEach(NoiseMode.displayed(m.noiseModes)) { mode in
                    Button { model.setNoise(mode) } label: {
                        HStack(spacing: 12) {
                            RowIcon(systemName: "circle", asset: mode.glyph)
                            Text(mode.longTitle).foregroundStyle(AuralisColor.label)
                            Spacer()
                            if s.noiseMode == mode {
                                Image(systemName: "checkmark").foregroundStyle(AuralisColor.accent).accessibilityHidden(true)
                            }
                        }
                        .frame(minHeight: AuralisMetrics.rowMinHeight - 8)
                        .contentShape(Rectangle())
                    }
                    .disabled(!model.canControl)
                    .accessibilityAddTraits(s.noiseMode == mode ? [.isSelected] : [])
                }
                if s.noiseMode == .anc, ConsumerCapabilities.showsAncStrength(m) {
                    LevelSteps(title: L("Cancelling strength"), levels: m.ancLevels, value: s.ancLevel, enabled: model.canControl) {
                        model.setAncLevel($0)
                    }
                    .padding(.vertical, 6)
                }
            } header: {
                SectionHeader(title: L("Mode"), status: model.sentStatus).textCase(nil)
            } footer: {
                Text(L("The earbuds don't report their mode, so Auralis shows the one it last sent.")
                     + (m.has(.ancLevel) || m.ancLevels > 1 ? "" : " " + L("Noise cancelling strength isn't adjustable on these earbuds.")))
            }
            .auralisRow()

            if ConsumerCapabilities.showsHoldModes(m) {
                Section {
                    HoldModesEditor(left: true)
                    HoldModesEditor(left: false)
                } header: {
                    Text(L("Pinch and hold switches between"))
                } footer: {
                    Text(L("Choose at least two. Applies to an earbud whose pinch and hold is set to noise control."))
                }
                .auralisRow()
            }

            if m.has(.voiceDetect) || m.has(.sirenDetect) {
                Section {
                    if m.has(.voiceDetect) {
                        ToggleRow(title: L("Voice detect"), subtitle: L("Switches to Ambient when you speak, then back"),
                                  isOn: s.voiceDetect, enabled: model.canControl) { model.setVoiceDetect($0) }
                        if m.has(.voiceDetectTimeout) {
                            VStack(alignment: .leading, spacing: 8) {
                                RowText(title: L("Return after"), experimental: m.isExperimental(.voiceDetectTimeout))
                                Picker(L("Return after"), selection: Binding<VoiceDetectTimeout?>(
                                    get: { s.voiceDetectTimeout },
                                    set: { if let t = $0 { model.setVoiceDetectTimeout(t) } })) {
                                    ForEach(VoiceDetectTimeout.allCases) { t in Text(L("%ld s", t.seconds)).tag(VoiceDetectTimeout?.some(t)) }
                                }
                                .pickerStyle(.segmented)
                                .disabled(!model.canControl)
                                if s.voiceDetectTimeout == nil {
                                    Text(L("Not set from Auralis yet")).font(.footnote).foregroundStyle(AuralisColor.tertiaryLabel)
                                }
                            }
                            .padding(.vertical, 4)
                        }
                    }
                    if m.has(.sirenDetect) {
                        ToggleRow(title: L("Siren detect"), subtitle: L("Switches to Ambient when a siren is nearby"),
                                  experimental: m.isExperimental(.sirenDetect), isOn: s.sirenDetect ?? false, enabled: model.canControl) {
                            model.setSirenDetect($0)
                        }
                    }
                } header: {
                    Text(L("Conversation"))
                } footer: {
                    if !m.experimentalFeatures.isEmpty {
                        Text(L("Experimental settings have worked in testing on Buds4 Pro but aren't confirmed for every firmware."))
                    }
                }
                .auralisRow()
            }
        }
        .auralisList()
        .navigationTitle(L("Noise control"))
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// Noise modes pinch-and-hold cycles through on one earbud. At least two stay selected.
struct HoldModesEditor: View {
    let left: Bool
    @EnvironmentObject private var model: AuralisModel

    var body: some View {
        let selected = model.store.holdModes(left: left)
        VStack(alignment: .leading, spacing: 6) {
            Text(left ? L("Left earbud") : L("Right earbud")).font(.subheadline.weight(.semibold))
            FlowLayout {
                ForEach(NoiseMode.displayed(model.budsModel.noiseModes)) { mode in
                    let on = selected.contains(mode)
                    Chip(title: mode.longTitle, selected: on, enabled: model.canControl) {
                        var next = selected
                        if on { next.remove(mode) } else { next.insert(mode) }
                        guard next.count >= 2 else { model.showToast(L("Choose at least two modes.")); return }
                        if left {
                            model.setHoldModes(left: next, right: model.store.holdModes(left: false))
                        } else {
                            model.setHoldModes(left: model.store.holdModes(left: true), right: next)
                        }
                    }
                }
            }
        }
        .padding(.vertical, 6)
    }
}

// MARK: - Earbud gestures

struct GesturesScreen: View {
    @EnvironmentObject private var model: AuralisModel
    @State private var side = true  // true = left

    var body: some View {
        let m = model.budsModel
        let t = model.settings.touch
        let detail = ConsumerCapabilities.showsGestureDetail(m)
        List {
            if !model.canControl { Section { DisconnectedNote() }.auralisRow() }
            Section {
                VStack(spacing: 10) {
                    HStack(spacing: 40) {
                        budButton(left: true)
                        budButton(left: false)
                    }
                    Text(L("Pinch the flat part of either stem.")).font(.footnote).foregroundStyle(AuralisColor.secondaryLabel)
                    if m.has(.touchHold) {
                        Text((side ? L("Left earbud") : L("Right earbud")) + ": " + L("Pinch and hold") + " · "
                             + (HoldAction(rawValue: side ? model.settings.holdLeft : model.settings.holdRight)?.title ?? "—"))
                            .font(.footnote.weight(.semibold)).foregroundStyle(AuralisColor.label)
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
            }
            .listRowBackground(AuralisColor.plate)

            if m.has(.touchLock) {
                Section {
                    ToggleRow(title: L("Pinch gestures"), subtitle: L("Turn off to stop accidental touches"),
                              isOn: t.enabled, enabled: model.canControl) { on in model.updateTouch { $0.enabled = on } }
                } header: {
                    SectionHeader(title: L("Touch controls"), status: model.sentStatus).textCase(nil)
                }
                .auralisRow()
            }

            if m.has(.touchLock), detail {
                Section(L("Media")) {
                    ToggleRow(title: L("Pinch"), subtitle: L("Play or pause"), isOn: t.tap, enabled: model.canControl) { on in model.updateTouch { $0.tap = on } }
                    ToggleRow(title: L("Double pinch"), subtitle: L("Next track"), isOn: t.doubleTap, enabled: model.canControl) { on in model.updateTouch { $0.doubleTap = on } }
                    ToggleRow(title: L("Triple pinch"), subtitle: L("Previous track"), isOn: t.tripleTap, enabled: model.canControl) { on in model.updateTouch { $0.tripleTap = on } }
                    if ConsumerCapabilities.showsSwipe(m) {
                        // Buds3 Pro keep pinch and hold on in this message (as in Samsung's app), so no switch for it.
                        ToggleRow(title: L("Swipe"), subtitle: L("Volume"), isOn: t.swipe, enabled: model.canControl) { on in model.updateTouch { $0.swipe = on } }
                    } else if ConsumerCapabilities.showsHoldSwitch(m) {
                        ToggleRow(title: L("Pinch and hold"), subtitle: holdSubtitle, isOn: t.hold, enabled: model.canControl) { on in model.updateTouch { $0.hold = on } }
                    }
                }
                .auralisRow()
            }

            if m.has(.touchHold) {
                Section {
                    holdPicker(left: true)
                    if model.settings.holdLeft == HoldAction.noiseControl.rawValue, ConsumerCapabilities.showsHoldModes(m) {
                        HoldModesEditor(left: true)
                    }
                    holdPicker(left: false)
                    if model.settings.holdRight == HoldAction.noiseControl.rawValue, ConsumerCapabilities.showsHoldModes(m) {
                        HoldModesEditor(left: false)
                    }
                } header: {
                    Text(L("Pinch and hold"))
                } footer: {
                    Text(L("What pinch and hold does on each earbud."))
                }
                .auralisRow()
            }

            if m.has(.touchLock), detail {
                Section(L("Calls")) {
                    ToggleRow(title: L("Double pinch"), subtitle: L("Answer or end a call"), isOn: t.callsDoubleTap, enabled: model.canControl) { on in model.updateTouch { $0.callsDoubleTap = on } }
                    ToggleRow(title: L("Pinch and hold"), subtitle: L("Decline a call"), isOn: t.callsHold, enabled: model.canControl) { on in model.updateTouch { $0.callsHold = on } }
                }
                .auralisRow()
            }

            if m.has(.lighting) {
                Section {
                    Picker(L("Lights"), selection: Binding(get: { t.lighting }, set: { v in model.updateTouch { $0.lighting = v } })) {
                        Text(L("Steady")).tag(1)
                        Text(L("Solid")).tag(2)
                        Text(L("Breathing")).tag(3)
                    }
                    .pickerStyle(.segmented)
                    .disabled(!model.canControl)
                } header: {
                    Text(L("Lights"))
                } footer: {
                    Text(L("Turn the lights on or off by pinching and holding both earbuds at once. Here you choose how they glow."))
                }
                .auralisRow()
            }

            if m.id == "buds4pro" {
                Section {
                    NavRow(title: L("Swipe for volume"), subtitle: L("Being tested. It uses a touch layout that isn't confirmed on Buds4 Pro."))
                    NavRow(title: L("Head gestures"), subtitle: L("Nod or shake to answer calls. Needs a Samsung phone."))
                } header: {
                    Text(L("Not available yet"))
                }
                .auralisRow()
            }

            if detail {
                Section {
                } footer: {
                    Text(L("Gestures are sent as one setting, so every change sends the whole configuration at once."))
                }
            }
        }
        .auralisList()
        .navigationTitle(L("Earbud gestures"))
        .navigationBarTitleDisplayMode(.inline)
    }

    private var holdSubtitle: String {
        HoldAction(rawValue: model.settings.holdLeft)?.title ?? L("Noise control")
    }

    private func budButton(left: Bool) -> some View {
        Button { side = left; Haptics.select() } label: {
            HardwareImage(name: model.finish.bud(left: left, pinch: side == left), height: 110)
                .frame(minWidth: 60, minHeight: 110)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(left ? L("Left earbud") : L("Right earbud"))
        .accessibilityAddTraits(side == left ? [.isSelected] : [])
        .accessibilityHint(L("Shows the pinch and hold action for this earbud"))
    }

    private func holdPicker(left: Bool) -> some View {
        let s = model.settings
        return VStack(alignment: .leading, spacing: 8) {
            Text(left ? L("Left earbud") : L("Right earbud")).font(.subheadline.weight(.semibold))
            Picker(left ? L("Left earbud") : L("Right earbud"), selection: Binding(get: { left ? s.holdLeft : s.holdRight }, set: { v in
                if left { model.setHold(left: v, right: s.holdRight) } else { model.setHold(left: s.holdLeft, right: v) }
            })) {
                ForEach(HoldAction.displayOrder) { Text($0.title).tag($0.rawValue) }
            }
            .pickerStyle(.segmented)
            .disabled(!model.canControl)
        }
        .padding(.vertical, 4)
    }
}

// MARK: - Find earbuds

struct FindScreen: View {
    @EnvironmentObject private var model: AuralisModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var pulse = false

    var body: some View {
        let ringing = model.findingBuds
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                if !model.canControl { DisconnectedNote() }
                VStack(spacing: 12) {
                    HStack(spacing: 36) {
                        HardwareImage(name: model.finish.bud(left: true), height: 120)
                        HardwareImage(name: model.finish.bud(left: false), height: 120)
                    }
                    .overlay {
                        if ringing {
                            Circle()
                                .stroke(AuralisColor.accent, lineWidth: 3)
                                .scaleEffect(reduceMotion ? 1.1 : (pulse ? 1.5 : 0.8))
                                .opacity(reduceMotion ? 0.8 : (pulse ? 0 : 0.9))
                                .frame(width: 140, height: 140)
                                .onAppear {
                                    guard !reduceMotion else { return }
                                    pulse = false
                                    withAnimation(.easeOut(duration: 1.2).repeatForever(autoreverses: false)) { pulse = true }
                                }
                                .accessibilityHidden(true)
                        }
                    }
                    Text(ringing ? L("Ringing…") : L("Find your earbuds")).font(.title3.weight(.semibold)).foregroundStyle(AuralisColor.label)
                    Text(L("Both earbuds play a sound that gets louder until you stop it."))
                        .font(.subheadline).foregroundStyle(AuralisColor.secondaryLabel).multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity)
                .padding(20)
                .background(AuralisColor.plate, in: RoundedRectangle(cornerRadius: AuralisMetrics.plateRadius, style: .continuous))
                .accessibilityElement(children: .combine)

                Label(L("Take the earbuds out of your ears first. The sound is loud."), systemImage: "exclamationmark.triangle")
                    .font(.subheadline)
                    .foregroundStyle(AuralisColor.label)
                    .symbolRenderingMode(.multicolor)

                Button(ringing ? L("Stop ringing") : L("Start ringing")) { model.toggleFind() }
                    .buttonStyle(PrimaryButtonStyle(prominent: !ringing))
                    .disabled(!model.canControl)

                if let status = model.sentStatus {
                    Text(status).font(.footnote).foregroundStyle(AuralisColor.secondaryLabel)
                }
                Text(L("Auralis can ring earbuds that are connected. It can't show where they are on a map."))
                    .font(.footnote).foregroundStyle(AuralisColor.secondaryLabel)
            }
            .padding(AuralisMetrics.margin)
        }
        .auralisScreen()
        .navigationTitle(L("Find earbuds"))
        .navigationBarTitleDisplayMode(.inline)
    }
}
