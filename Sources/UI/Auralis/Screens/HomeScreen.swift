import SwiftUI

/// Home: Precision Hybrid. Hardware plate with battery, Material Keys, profiles and quick tiles,
/// in the user's Home layout order (Settings › Appearance › Home layout).
struct HomeScreen: View {
    @EnvironmentObject private var model: AuralisModel
    @EnvironmentObject private var router: AuralisRouter

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: AuralisMetrics.sectionGap) {
                HomeHeader()
                ConnectionBannerView(phase: model.phase,
                                     openSettings: model.openSystemSettings,
                                     chooseEarbuds: { model.showAddEarbuds = true },
                                     retry: { model.buds.reconnect() })
                if model.hasNoEarbuds {
                    AuralisCard {
                        EmptyStateView(symbol: "earbuds",
                                       title: L("Add your earbuds"),
                                       message: L("Pair your Galaxy Buds4 Pro in iOS Settings › Bluetooth, then add them here. Auralis shows battery, noise control and sound settings."),
                                       actionTitle: L("Add earbuds")) { model.showAddEarbuds = true }
                    }
                }
                ForEach(model.layout.sections) { section in
                    switch section {
                    case .battery: HomeBatterySection()
                    case .noise: if model.budsModel.noiseModes.count > 1 { HomeNoiseSection() }
                    case .profiles: HomeProfilesSection()
                    case .tiles: HomeTilesSection()
                    default: EmptyView()
                    }
                }
                Text(L("Auralis is an independent app. It isn't made, endorsed or supported by Samsung."))
                    .font(.footnote)
                    .foregroundStyle(AuralisColor.tertiaryLabel)
                    .frame(maxWidth: .infinity)
                    .multilineTextAlignment(.center)
            }
            .padding(.horizontal, AuralisMetrics.margin)
            .padding(.bottom, 24)
        }
        .auralisScreen()
        .toolbar(.hidden, for: .navigationBar)
        .task {
            // First run: if nothing was found automatically, offer the device picker (as Phase 4 did).
            guard !model.buds.hasKnownDevice else { return }
            try? await Task.sleep(nanoseconds: 2_500_000_000)
            if model.buds.state != .ready && model.buds.state != .connecting && !model.buds.hasKnownDevice {
                model.showAddEarbuds = true
            }
        }
    }
}

private struct HomeHeader: View {
    @EnvironmentObject private var model: AuralisModel
    @EnvironmentObject private var router: AuralisRouter

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(model.deviceTitle)
                    .font(.largeTitle.bold())
                    .foregroundStyle(AuralisColor.label)
                    .lineLimit(2)
                    .minimumScaleFactor(0.7)
                    .accessibilityAddTraits(.isHeader)
                HStack(spacing: 6) {
                    Circle()
                        .fill(model.phase == .connected ? AuralisColor.accent : AuralisColor.experimental)
                        .frame(width: 8, height: 8)
                        .accessibilityHidden(true)
                    Text(model.phase.statusText).font(.subheadline).foregroundStyle(AuralisColor.secondaryLabel)
                    if model.phase == .connected, model.budsModel != .unknown, model.buds.deviceName != nil,
                       model.buds.deviceName != model.budsModel.name {
                        Text("· " + model.budsModel.name).font(.subheadline).foregroundStyle(AuralisColor.tertiaryLabel)
                            .lineLimit(1)
                    }
                }
                .accessibilityElement(children: .combine)
            }
            Spacer(minLength: 8)
            Button { router.push(.devices) } label: {
                Image(systemName: "earbuds")
                    .font(.title3)
                    .foregroundStyle(AuralisColor.label)
                    .frame(width: 44, height: 44)
                    .background(AuralisColor.cell, in: Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(L("Devices"))
        }
        .padding(.top, 8)
    }
}

// MARK: - Battery

private struct HomeBatterySection: View {
    @EnvironmentObject private var model: AuralisModel
    @EnvironmentObject private var router: AuralisRouter

    var body: some View {
        Button { router.open(.battery) } label: {
            HardwarePlate(left: model.cell(.left), right: model.cell(.right), caseCell: model.cell(.caseLevel),
                          finish: model.finish, footer: model.batteryFooter, stale: model.batteryStale)
        }
        .buttonStyle(PressScaleStyle())
        .accessibilityHint(L("Opens Battery"))
    }
}

// MARK: - Noise control

private struct HomeNoiseSection: View {
    @EnvironmentObject private var model: AuralisModel

    var body: some View {
        let m = model.budsModel
        let mode = model.settings.noiseMode
        VStack(alignment: .leading, spacing: AuralisMetrics.headerGap) {
            SectionHeader(title: L("Noise control"), status: model.sentStatus)
            MaterialKeys(modes: NoiseMode.displayed(m.noiseModes), selected: mode, enabled: model.canControl) {
                model.setNoise($0)
            }
            NoiseTray(mode: mode)
        }
    }
}

/// Contextual control under the keys: ambient level, ANC strength or a short note.
struct NoiseTray: View {
    @EnvironmentObject private var model: AuralisModel
    let mode: NoiseMode?

    var body: some View {
        let m = model.budsModel
        Group {
            if (mode == .ambient || mode == .adaptive), ConsumerCapabilities.showsAmbientLevel(m) {
                AuralisCard(padding: 14) {
                    LevelSteps(title: L("Ambient level"), levels: m.ambientLevels, value: model.settings.ambientLevel,
                               enabled: model.canControl) { model.setAmbientLevel($0) }
                }
            } else if mode == .anc, ConsumerCapabilities.showsAncStrength(m) {
                AuralisCard(padding: 14) {
                    LevelSteps(title: L("Cancelling strength"), levels: m.ancLevels, value: model.settings.ancLevel,
                               enabled: model.canControl) { model.setAncLevel($0) }
                }
            } else if mode == .off {
                Text(L("No cancellation and no ambient sound."))
                    .font(.footnote).foregroundStyle(AuralisColor.secondaryLabel).padding(.horizontal, 4)
            } else if mode == nil {
                Text(L("The earbuds don't report their mode, so Auralis shows the one it last sent."))
                    .font(.footnote).foregroundStyle(AuralisColor.secondaryLabel).padding(.horizontal, 4)
            }
        }
    }
}

// MARK: - Profiles

private struct HomeProfilesSection: View {
    @EnvironmentObject private var model: AuralisModel
    @EnvironmentObject private var router: AuralisRouter

    var body: some View {
        let list = model.profiles.profiles
        VStack(alignment: .leading, spacing: AuralisMetrics.headerGap) {
            SectionHeader(title: L("Profiles"), actionTitle: L("All profiles")) { router.push(.profiles) }
            if list.isEmpty {
                AuralisCard {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(L("Save your first profile")).font(.headline).foregroundStyle(AuralisColor.label)
                        Text(L("A profile stores noise control, EQ and balance so you can switch in one tap."))
                            .font(.footnote).foregroundStyle(AuralisColor.secondaryLabel)
                        Chip(title: L("New"), selected: false) { router.push(.profileEditor(nil)) }
                    }
                }
            } else {
                ScrollView(.horizontal) {
                    HStack(spacing: 8) {
                        ForEach(list) { p in
                            Chip(title: p.name, selected: model.profileState(p) == .active) { model.applyProfile(p) }
                                .accessibilityHint(L("Applies this profile"))
                        }
                        Chip(title: "+ " + L("New"), selected: false) { router.push(.profileEditor(nil)) }
                            .accessibilityLabel(L("New profile"))
                    }
                    .padding(.horizontal, 1)
                }
                .scrollIndicators(.hidden)
            }
        }
    }
}

// MARK: - Quick tiles

private struct HomeTilesSection: View {
    @EnvironmentObject private var model: AuralisModel
    @EnvironmentObject private var router: AuralisRouter
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let m = model.budsModel
        let columns = typeSize.isAccessibilitySize ? [GridItem(.flexible())]
            : [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]
        LazyVGrid(columns: columns, spacing: 12) {
            if m.has(.equalizer) {
                QuickTile(title: L("Equalizer"), value: model.equalizerName, showsChevron: true,
                          action: { router.open(.sound) }) {
                    EQCurveShape(bands: model.equalizerCurve)
                        .stroke(AuralisColor.accent, style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                        .frame(height: 22)
                        .accessibilityHidden(true)
                }
                .accessibilityLabel(L("Equalizer") + ", " + model.equalizerName)
            }
            VolumeTile()
            if m.has(.voiceDetect) {
                QuickTile(title: L("Voice detect"), value: voiceValue,
                          subtitle: L("Ambient when you speak"),
                          action: { model.setVoiceDetect(!model.settings.voiceDetect) }) { EmptyView() }
                    .accessibilityLabel(L("Voice detect"))
                    .accessibilityValue(voiceValue)
                    .accessibilityAddTraits(model.settings.voiceDetect ? [.isSelected] : [])
                    .disabled(!model.canControl)
                    .opacity(model.canControl ? 1 : 0.6)
            }
            if m.has(.findMyBuds) {
                QuickTile(title: L("Find earbuds"), value: model.findingBuds ? L("Ringing…") : L("Ring"),
                          showsChevron: true, action: { router.push(.find) }) { EmptyView() }
            }
        }
    }

    private var voiceValue: String {
        let s = model.settings
        guard s.voiceDetect else { return L("Off") }
        if model.budsModel.has(.voiceDetectTimeout), let t = s.voiceDetectTimeout { return L("On · %ld s", t.seconds) }
        return L("On")
    }
}

/// Earbud volume reported over LE Audio. Buttons step it; the slider sends once, on release.
private struct VolumeTile: View {
    @EnvironmentObject private var model: AuralisModel
    @State private var value: Double = 0
    @State private var editing = false

    var body: some View {
        let reported = model.volume
        QuickTile(title: L("Volume"), value: reported.map { "\(VolumeText.percent(editing ? Int(value) : $0))%" } ?? "—",
                  subtitle: reported == nil ? L("Not reported") : nil) {
            HStack(spacing: 2) {
                RoundIconButton(systemName: "minus", label: L("Volume down"), enabled: model.canControl && reported != nil) {
                    model.stepVolume(up: false)
                }
                Slider(value: $value, in: 0...255) { isEditing in
                    editing = isEditing
                    if !isEditing { model.setVolume(Int(value)) }
                }
                .disabled(!model.canControl || reported == nil)
                .accessibilityLabel(L("Earbud volume"))
                .accessibilityValue("\(VolumeText.percent(Int(value))) %")
                RoundIconButton(systemName: "plus", label: L("Volume up"), enabled: model.canControl && reported != nil) {
                    model.stepVolume(up: true)
                }
            }
        }
        .onAppear { value = Double(reported ?? 0) }
        .onValueChange(of: reported) { new in if !editing, let new { value = Double(new) } }
    }
}
