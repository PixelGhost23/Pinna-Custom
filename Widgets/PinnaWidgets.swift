import ActivityKit
import AppIntents
import SwiftUI
import WidgetKit

// MARK: - Bundle

@main
struct PinnaWidgetBundle: WidgetBundle {
    var body: some Widget {
        BatteryWidget()
        NoiseWidget()
        BudsWidget()
        if #available(iOS 16.2, *) {
            BatteryLiveActivity()
        }
        if #available(iOS 18.0, *) {
            NoiseCancellingControl()
            AmbientControl()
            NoiseOffControl()
            AdaptiveControl()
        }
    }
}

// MARK: - Timeline

struct BudsEntry: TimelineEntry {
    let date: Date
    let snapshot: SharedSnapshot

    var mode: NoiseMode? { snapshot.noiseMode.flatMap(NoiseMode.init(rawValue:)) }
    var hasData: Bool { snapshot.left != nil || snapshot.right != nil || snapshot.caseLevel != nil || snapshot.noiseMode != nil }

    static let preview = BudsEntry(date: Date(), snapshot: SharedSnapshot(
        deviceName: "Galaxy Buds3 Pro", left: 85, right: 90, caseLevel: 60,
        noiseMode: NoiseMode.anc.rawValue, connected: true, updated: Date()))
}

struct BudsProvider: TimelineProvider {
    func placeholder(in context: Context) -> BudsEntry { .preview }

    func getSnapshot(in context: Context, completion: @escaping (BudsEntry) -> Void) {
        let entry = BudsEntry(date: Date(), snapshot: SharedState.load())
        completion(context.isPreview && !entry.hasData ? .preview : entry)
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<BudsEntry>) -> Void) {
        // The app pushes fresh data and reloads; this is only a fallback.
        let entry = BudsEntry(date: Date(), snapshot: SharedState.load())
        completion(Timeline(entries: [entry], policy: .after(Date().addingTimeInterval(15 * 60))))
    }
}

// MARK: - Style

enum WStyle {
    /// Auralis tokens (Sources/Shared/AuralisTokens.swift), light and dark.
    static let accent = AuralisColor.accent
    static let label = AuralisColor.label
    static let background = AuralisColor.plate

    /// Low is amber and always paired with the number; colour is never the only signal.
    static func battery(_ level: Int?) -> Color {
        guard let level else { return AuralisColor.tertiaryLabel }
        return level <= 15 ? AuralisColor.experimental : AuralisColor.accent
    }
}

extension View {
    /// Widget background: required container background on iOS 17+.
    @ViewBuilder
    func widgetBackground() -> some View {
        if #available(iOS 17.0, *) {
            self.containerBackground(for: .widget) { WStyle.background }
        } else {
            self.background(WStyle.background)
        }
    }
}

// MARK: - Pieces

struct Ring: View {
    let level: Int?
    let label: String
    var size: CGFloat = 46

    var body: some View {
        VStack(spacing: 4) {
            ZStack {
                Circle().stroke(AuralisColor.rail, lineWidth: size * 0.11)
                Circle()
                    .trim(from: 0, to: CGFloat(level ?? 0) / 100)
                    .stroke(WStyle.battery(level), style: StrokeStyle(lineWidth: size * 0.11, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                Text(level.map { "\($0)" } ?? "–")
                    .font(.system(size: size * 0.3, weight: .bold, design: .rounded))
                    .minimumScaleFactor(0.6)
            }
            .frame(width: size, height: size)
            Text(label).font(.caption2.weight(.medium)).opacity(0.85).lineLimit(1)
        }
        .foregroundStyle(WStyle.label)
    }
}

struct ModeButton: View {
    let option: NoiseModeOption
    let selected: Bool

    var body: some View {
        let content = VStack(spacing: 3) {
            Image(systemName: option.mode.symbol).font(.system(size: 15, weight: .semibold))
            Text(option.mode.title).font(.system(size: 10, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.6)
        }
        .frame(maxWidth: .infinity, minHeight: 44)
        .foregroundStyle(selected ? AuralisColor.keyOnLabel : AuralisColor.label)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous)
            .fill(selected ? AnyShapeStyle(AuralisColor.keyOn) : AnyShapeStyle(AuralisColor.keyRail)))
        .accessibilityAddTraits(selected ? [.isSelected] : [])

        if #available(iOS 17.0, *) {
            Button(intent: WidgetSetNoiseModeIntent(mode: option)) { content }
                .buttonStyle(.plain)
        } else {
            content
        }
    }
}

private func modeOptions() -> [NoiseModeOption] {
    // Without a known model show the common modes; adaptive only when it was used.
    [.off, .anc, .ambient, .adaptive]
}

struct EmptyHint: View {
    var body: some View {
        Text(L("Open Auralis once to connect."))
            .font(.caption)
            .foregroundStyle(WStyle.label)
            .multilineTextAlignment(.center)
    }
}

// MARK: - Battery widget (Home Screen + Lock Screen)

struct BatteryWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "io.github.zasaonsk.pinna.battery", provider: BudsProvider()) { entry in
            BatteryWidgetView(entry: entry).widgetURL(URL(string: "auralis://battery"))
        }
        .configurationDisplayName(L("Battery"))
        .description(L("Battery of your earbuds and the case."))
        .supportedFamilies([.systemSmall, .accessoryCircular, .accessoryRectangular, .accessoryInline])
    }
}

struct BatteryWidgetView: View {
    let entry: BudsEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        switch family {
        case .accessoryInline:
            Text("\(L("L")) \(text(entry.snapshot.left)) · \(L("R")) \(text(entry.snapshot.right)) · \(L("Case")) \(text(entry.snapshot.caseLevel))")
        case .accessoryCircular:
            ZStack {
                AccessoryWidgetBackground()
                VStack(spacing: 0) {
                    side(L("L"), entry.snapshot.left)
                    side(L("R"), entry.snapshot.right)
                }
            }
            .lockScreenBackground()
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 2) {
                Label(entry.snapshot.deviceName ?? "Auralis", systemImage: "earbuds").font(.caption.weight(.semibold)).lineLimit(1)
                Text("\(L("Left")) \(text(entry.snapshot.left)) · \(L("Right")) \(text(entry.snapshot.right))").font(.caption)
                (Text("\(L("Case")) \(text(entry.snapshot.caseLevel))") + age).font(.caption).lineLimit(1)
            }
            .lockScreenBackground()
        default:
            VStack(spacing: 10) {
                HStack {
                    Image(systemName: "earbuds").font(.caption.weight(.bold))
                    Text(entry.snapshot.deviceName ?? "Auralis").font(.caption.weight(.semibold)).lineLimit(1)
                    Spacer(minLength: 0)
                    if let updated = entry.snapshot.updated {
                        Text(updated, style: .relative).font(.caption2).opacity(0.7).lineLimit(1)
                    }
                }
                .foregroundStyle(WStyle.label)
                if entry.hasData {
                    HStack(spacing: 6) {
                        Ring(level: entry.snapshot.left, label: L("L"), size: 38)
                        Ring(level: entry.snapshot.right, label: L("R"), size: 38)
                    }
                    Ring(level: entry.snapshot.caseLevel, label: L("Case"), size: 30)
                } else {
                    Spacer()
                    EmptyHint()
                    Spacer()
                }
            }
            .widgetBackground()
        }
    }

    private func text(_ v: Int?) -> String { v.map { "\($0)%" } ?? "–" }

    /// " · 4 min" since the app last wrote new values; iOS keeps it ticking without a reload.
    private var age: Text {
        guard let updated = entry.snapshot.updated else { return Text("") }
        return Text(" · ") + Text(updated, style: .relative)
    }

    /// One line of the circular Lock Screen widget, e.g. "Ľ 85".
    private func side(_ label: String, _ level: Int?) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 3) {
            Text(label).font(.system(size: 11, weight: .semibold)).opacity(0.7)
            Text(level.map { "\($0)" } ?? "–").font(.system(size: 17, weight: .bold, design: .rounded))
        }
        .minimumScaleFactor(0.7)
        .widgetAccentable()
    }
}

extension View {
    /// Lock Screen widgets need an (empty) container background on iOS 17+.
    @ViewBuilder
    func lockScreenBackground() -> some View {
        if #available(iOS 17.0, *) {
            self.containerBackground(for: .widget) { Color.clear }
        } else {
            self
        }
    }
}

// MARK: - Noise control widget

struct NoiseWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "io.github.zasaonsk.pinna.noise", provider: BudsProvider()) { entry in
            NoiseWidgetView(entry: entry).widgetURL(URL(string: "auralis://home"))
        }
        .configurationDisplayName(L("Noise control"))
        .description(L("Switch noise control from the Home Screen."))
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

struct NoiseWidgetView: View {
    let entry: BudsEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: entry.mode?.symbol ?? "waveform").font(.subheadline.weight(.bold))
                Text(entry.mode?.title ?? L("Noise control")).font(.subheadline.weight(.semibold)).lineLimit(1)
                Spacer(minLength: 0)
            }
            .foregroundStyle(WStyle.label)
            if family == .systemSmall {
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 6), GridItem(.flexible(), spacing: 6)], spacing: 6) {
                    ForEach(modeOptions(), id: \.self) { option in
                        ModeButton(option: option, selected: entry.mode == option.mode)
                    }
                }
            } else {
                HStack(spacing: 6) {
                    ForEach(modeOptions(), id: \.self) { option in
                        ModeButton(option: option, selected: entry.mode == option.mode)
                    }
                }
                Spacer(minLength: 0)
            }
        }
        .widgetBackground()
    }
}

// MARK: - Battery + noise widget

struct BudsWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "io.github.zasaonsk.pinna.buds", provider: BudsProvider()) { entry in
            BudsWidgetView(entry: entry).widgetURL(URL(string: "auralis://home"))
        }
        .configurationDisplayName(L("Battery & noise control"))
        .description(L("Battery of your earbuds and the case."))
        .supportedFamilies([.systemMedium, .systemLarge])
    }
}

struct BudsWidgetView: View {
    let entry: BudsEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        VStack(alignment: .leading, spacing: family == .systemLarge ? 16 : 10) {
            HStack(spacing: 6) {
                Image(systemName: "earbuds").font(.caption.weight(.bold))
                Text(entry.snapshot.deviceName ?? "Auralis").font(.caption.weight(.semibold)).lineLimit(1)
                Spacer(minLength: 0)
                if let updated = entry.snapshot.updated {
                    Text(updated, style: .relative).font(.caption2).opacity(0.7)
                }
            }
            .foregroundStyle(WStyle.label)
            HStack(spacing: 0) {
                let size: CGFloat = family == .systemLarge ? 64 : 40
                Ring(level: entry.snapshot.left, label: L("Left"), size: size).frame(maxWidth: .infinity)
                Ring(level: entry.snapshot.right, label: L("Right"), size: size).frame(maxWidth: .infinity)
                Ring(level: entry.snapshot.caseLevel, label: L("Case"), size: size).frame(maxWidth: .infinity)
            }
            HStack(spacing: 6) {
                ForEach(modeOptions(), id: \.self) { option in
                    ModeButton(option: option, selected: entry.mode == option.mode)
                }
            }
            if family == .systemLarge { Spacer(minLength: 0) }
        }
        .widgetBackground()
    }
}

// MARK: - Live Activity (Lock Screen + Dynamic Island)

@available(iOS 16.2, *)
struct BatteryLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: BatteryActivityAttributes.self) { context in
            HStack(spacing: 12) {
                Label(context.attributes.deviceName, systemImage: "earbuds")
                    .font(.subheadline.weight(.semibold)).lineLimit(1)
                Spacer(minLength: 0)
                LiveLevel(label: L("L"), level: context.state.left)
                LiveLevel(label: L("R"), level: context.state.right)
                LiveLevel(label: L("Case"), level: context.state.caseLevel)
            }
            .padding(16)
            .foregroundStyle(WStyle.label)
            .opacity(context.isStale ? 0.55 : 1)
            .activityBackgroundTint(AuralisColor.cell)
            .activitySystemActionForegroundColor(AuralisColor.accent)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) { LiveLevel(label: L("L"), level: context.state.left) }
                DynamicIslandExpandedRegion(.trailing) { LiveLevel(label: L("R"), level: context.state.right) }
                DynamicIslandExpandedRegion(.center) {
                    Label(context.attributes.deviceName, systemImage: "earbuds").font(.caption.weight(.semibold)).lineLimit(1)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    Text("\(L("Case")) \(LiveLevel.text(context.state.caseLevel))").font(.caption).opacity(0.8)
                }
            } compactLeading: {
                Text("\(L("L")) \(LiveLevel.text(context.state.left))").font(.caption.weight(.semibold))
                    .foregroundStyle(WStyle.battery(context.state.left))
            } compactTrailing: {
                Text("\(L("R")) \(LiveLevel.text(context.state.right))").font(.caption.weight(.semibold))
                    .foregroundStyle(WStyle.battery(context.state.right))
            } minimal: {
                Image(systemName: "earbuds")
            }
        }
    }
}

struct LiveLevel: View {
    let label: String
    let level: Int?

    static func text(_ level: Int?) -> String { level.map { "\($0)%" } ?? "–" }

    var body: some View {
        VStack(spacing: 1) {
            Text(Self.text(level)).font(.system(.title3, design: .rounded).weight(.bold))
                .foregroundStyle(WStyle.battery(level))
            Text(label).font(.caption2).opacity(0.75).lineLimit(1)
        }
        .frame(minWidth: 44)
    }
}

// MARK: - Control Center (iOS 18)

@available(iOS 18.0, *)
struct NoiseCancellingProvider: ControlValueProvider {
    var previewValue: Bool { true }
    func currentValue() async throws -> Bool {
        SharedState.load().noiseMode == NoiseMode.anc.rawValue
    }
}

@available(iOS 18.0, *)
struct NoiseCancellingControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "io.github.zasaonsk.pinna.control.anc", provider: NoiseCancellingProvider()) { isOn in
            ControlWidgetToggle(L("Noise cancelling"), isOn: isOn, action: SetNoiseCancellingIntent()) { on in
                Label(on ? L("ANC") : L("Ambient"), systemImage: on ? "person.wave.2.fill" : "ear")
            }
            .tint(WStyle.accent)
        }
        .displayName(LocalizedStringResource(stringLiteral: L("Noise cancelling")))
        .description(LocalizedStringResource(stringLiteral: L("Switches noise cancelling on or off.")))
    }
}

@available(iOS 18.0, *)
struct AmbientControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "io.github.zasaonsk.pinna.control.ambient") {
            ControlWidgetButton(action: WidgetSetNoiseModeIntent(mode: .ambient)) {
                Label(NoiseMode.ambient.title, systemImage: NoiseMode.ambient.symbol)
            }
        }
        .displayName(LocalizedStringResource(stringLiteral: NoiseMode.ambient.title))
        .description(LocalizedStringResource(stringLiteral: L("Sets this noise mode.")))
    }
}

@available(iOS 18.0, *)
struct NoiseOffControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "io.github.zasaonsk.pinna.control.off") {
            ControlWidgetButton(action: WidgetSetNoiseModeIntent(mode: .off)) {
                Label(NoiseMode.off.title, systemImage: NoiseMode.off.symbol)
            }
        }
        .displayName(LocalizedStringResource(stringLiteral: L("Noise control") + ": " + NoiseMode.off.title))
        .description(LocalizedStringResource(stringLiteral: L("Sets this noise mode.")))
    }
}

@available(iOS 18.0, *)
struct AdaptiveControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "io.github.zasaonsk.pinna.control.adaptive") {
            ControlWidgetButton(action: WidgetSetNoiseModeIntent(mode: .adaptive)) {
                Label(NoiseMode.adaptive.title, systemImage: NoiseMode.adaptive.symbol)
            }
        }
        .displayName(LocalizedStringResource(stringLiteral: NoiseMode.adaptive.title))
        .description(LocalizedStringResource(stringLiteral: L("Sets this noise mode.")))
    }
}
