import SwiftUI
import UIKit

// Auralis design system (Gate 3, "Sculptural Precision"). Components take plain values and
// closures, so they render in previews without Bluetooth. Colours: AuralisColors.swift.

enum AuralisMetrics {
    static let margin: CGFloat = 16
    static let sectionGap: CGFloat = 22
    static let headerGap: CGFloat = 8
    static let rowMinHeight: CGFloat = 52
    static let groupRadius: CGFloat = 22
    static let plateRadius: CGFloat = 26
    static let railRadius: CGFloat = 22
    static let keyRadius: CGFloat = 17
    static let keyHeight: CGFloat = 64
    static let buttonRadius: CGFloat = 16
    static let minTarget: CGFloat = 44
    static let tileMinHeight: CGFloat = 104
}

// MARK: - Local preferences

/// Earbud finish for the illustrations. Auralis can't read the colour of the earbuds.
enum EarbudFinish: String, CaseIterable, Identifiable {
    case graphite, silver
    static let storageKey = "auralis.finish"
    var id: String { rawValue }
    var title: String { self == .graphite ? L("Graphite") : L("Silver") }
    private var asset: String { self == .graphite ? "Graphite" : "Silver" }
    func bud(left: Bool, pinch: Bool = false) -> String { "Bud\(asset)\(left ? "Left" : "Right")\(pinch ? "Pinch" : "")" }
    func caseImage(reported: Bool) -> String { "Case\(asset)\(reported ? "" : "NotReported")" }
}

/// Theme preference (Settings › Appearance).
enum AppearancePreference: String, CaseIterable, Identifiable {
    case system, light, dark
    static let storageKey = "auralis.appearance"
    var id: String { rawValue }
    var title: String {
        switch self {
        case .system: return L("System")
        case .light: return L("Light")
        case .dark: return L("Dark")
        }
    }
    var colorScheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }
}

extension NoiseMode {
    /// Material Keys order: Off, Ambient, Adaptive, ANC.
    static let displayOrder: [NoiseMode] = [.off, .ambient, .adaptive, .anc]
    static func displayed(_ modes: [NoiseMode]) -> [NoiseMode] { displayOrder.filter(modes.contains) }

    /// Auralis glyph (template asset).
    var glyph: String {
        switch self {
        case .off: return "NoiseOff"
        case .ambient: return "NoiseAmbient"
        case .adaptive: return "NoiseAdaptive"
        case .anc: return "NoiseAnc"
        }
    }

    var longTitle: String {
        switch self {
        case .off: return L("Off")
        case .ambient: return L("Ambient sound")
        case .adaptive: return L("Adaptive")
        case .anc: return L("Noise cancelling")
        }
    }
}

// MARK: - Containers

/// Grouped surface: tiles, chart cards and custom groups.
struct AuralisCard<Content: View>: View {
    var padding: CGFloat = 16
    @ViewBuilder var content: Content

    var body: some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(AuralisColor.cell, in: RoundedRectangle(cornerRadius: AuralisMetrics.groupRadius, style: .continuous))
    }
}

/// Sentence-case section header with an optional trailing action or status.
struct SectionHeader: View {
    let title: String
    var status: String? = nil
    var actionTitle: String? = nil
    var action: (() -> Void)? = nil

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(AuralisColor.label)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 8)
            if let status {
                Text(status)
                    .font(.footnote)
                    .foregroundStyle(AuralisColor.secondaryLabel)
                    .transition(.opacity)
                    .id(status)
            }
            if let actionTitle, let action {
                Button(actionTitle, action: action)
                    .font(.subheadline)
                    .foregroundStyle(AuralisColor.accent)
                    .frame(minHeight: AuralisMetrics.minTarget)
            }
        }
        .padding(.horizontal, 4)
    }
}

/// "Experimental" as a word in amber, read as part of the row label.
struct ExperimentalLabel: View {
    var text = L("Experimental")
    var body: some View {
        Text(text).font(.footnote).foregroundStyle(AuralisColor.experimental)
    }
}

/// Row icon in a small rounded square.
struct RowIcon: View {
    let systemName: String
    var asset: String? = nil

    var body: some View {
        Group {
            if let asset {
                Image(asset).renderingMode(.template).resizable().scaledToFit().padding(5)
            } else {
                Image(systemName: systemName).font(.body)
            }
        }
        .foregroundStyle(AuralisColor.label)
        .frame(width: 30, height: 30)
        .background(AuralisColor.cell2, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .accessibilityHidden(true)
    }
}

/// Title, optional subtitle and Experimental label: the label part of list rows.
struct RowText: View {
    let title: String
    var subtitle: String? = nil
    var experimental = false

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).foregroundStyle(AuralisColor.label)
            if let subtitle {
                Text(subtitle).font(.footnote).foregroundStyle(AuralisColor.secondaryLabel)
            }
            if experimental { ExperimentalLabel() }
        }
        .padding(.vertical, 4)
    }
}

/// A navigation row: icon, title, subtitle and trailing value.
struct NavRow: View {
    var icon: String? = nil
    var asset: String? = nil
    let title: String
    var subtitle: String? = nil
    var value: String? = nil
    var experimental = false

    var body: some View {
        HStack(spacing: 12) {
            if let icon { RowIcon(systemName: icon, asset: asset) }
            RowText(title: title, subtitle: subtitle, experimental: experimental)
            Spacer(minLength: 8)
            if let value {
                Text(value).foregroundStyle(AuralisColor.secondaryLabel).lineLimit(1)
            }
        }
        .frame(minHeight: AuralisMetrics.rowMinHeight - 8)
        .accessibilityElement(children: .combine)
    }
}

/// Toggle row that shows "Experimental" in the subtitle area.
struct ToggleRow: View {
    let title: String
    var subtitle: String? = nil
    var experimental = false
    let isOn: Bool
    var enabled = true
    let set: (Bool) -> Void

    var body: some View {
        Toggle(isOn: Binding(get: { isOn }, set: set)) {
            RowText(title: title, subtitle: subtitle, experimental: experimental)
        }
        .tint(AuralisColor.accent)
        .disabled(!enabled)
        .frame(minHeight: AuralisMetrics.rowMinHeight - 8)
    }
}

extension View {
    /// Inset grouped list on the Auralis background.
    func auralisList() -> some View {
        self.listStyle(.insetGrouped)
            .scrollContentBackground(.hidden)
            .background(AuralisColor.background)
    }

    /// Row surface inside `auralisList()`.
    func auralisRow() -> some View { self.listRowBackground(AuralisColor.cell) }

    /// Screen background for scroll views.
    func auralisScreen() -> some View { self.background(AuralisColor.background.ignoresSafeArea()) }
}

// MARK: - Buttons

struct PrimaryButtonStyle: ButtonStyle {
    var prominent = true
    var destructive = false
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.body.weight(.semibold))
            .frame(maxWidth: .infinity, minHeight: 50)
            .foregroundStyle(destructive ? AuralisColor.destructive : (prominent ? AuralisColor.onAccent : AuralisColor.accent))
            .background(prominent ? AuralisColor.accent : (destructive ? AuralisColor.cell : AuralisColor.accentSoft),
                        in: RoundedRectangle(cornerRadius: AuralisMetrics.buttonRadius, style: .continuous))
            .opacity(isEnabled ? (configuration.isPressed ? 0.8 : 1) : 0.45)
            .contentShape(Rectangle())
    }
}

/// 36 pt round button with a 44 pt hit area.
struct RoundIconButton: View {
    let systemName: String
    let label: String
    var enabled = true
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.body.weight(.semibold))
                .foregroundStyle(AuralisColor.label)
                .frame(width: 36, height: 36)
                .background(AuralisColor.cell2, in: Circle())
                .frame(width: AuralisMetrics.minTarget, height: AuralisMetrics.minTarget)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.4)
        .accessibilityLabel(label)
    }
}

// MARK: - Connection banner

struct ConnectionBannerView: View {
    let phase: ConnectionPhase
    let openSettings: () -> Void
    let chooseEarbuds: () -> Void
    let retry: () -> Void

    var body: some View {
        if let title = phase.bannerTitle {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 10) {
                    if phase == .connecting {
                        ProgressView()
                    } else {
                        Image(systemName: phase.opensSystemSettings ? "antenna.radiowaves.left.and.right.slash" : "exclamationmark.circle")
                            .foregroundStyle(AuralisColor.experimental)
                            .accessibilityHidden(true)
                    }
                    Text(title).font(.headline).foregroundStyle(AuralisColor.label)
                }
                if let message = phase.bannerMessage {
                    Text(message).font(.footnote).foregroundStyle(AuralisColor.secondaryLabel)
                        .fixedSize(horizontal: false, vertical: true)
                }
                HStack(spacing: 10) {
                    if phase.opensSystemSettings {
                        Button(L("Open Settings"), action: openSettings).buttonStyle(PrimaryButtonStyle())
                    } else if phase != .connecting {
                        Button(L("Choose earbuds"), action: chooseEarbuds).buttonStyle(PrimaryButtonStyle())
                        Button(L("Retry"), action: retry).buttonStyle(PrimaryButtonStyle(prominent: false))
                    }
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(AuralisColor.cell, in: RoundedRectangle(cornerRadius: AuralisMetrics.groupRadius, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: AuralisMetrics.groupRadius, style: .continuous)
                .strokeBorder(AuralisColor.experimental.opacity(0.35), lineWidth: 1))
            .accessibilityElement(children: .contain)
        }
    }
}

/// One line shown above controls while nothing can be sent.
struct DisconnectedNote: View {
    var body: some View {
        Label(L("Changes can't be sent until the earbuds reconnect."), systemImage: "exclamationmark.circle")
            .font(.footnote)
            .foregroundStyle(AuralisColor.secondaryLabel)
    }
}

// MARK: - Hardware plate and battery

/// Earbud or case artwork. Decorative: the battery column carries the information.
struct HardwareImage: View {
    let name: String
    var height: CGFloat
    var dimmed = false

    var body: some View {
        Image(name)
            .resizable()
            .scaledToFit()
            .frame(height: height)
            .opacity(dimmed ? 0.45 : 1)
            .accessibilityHidden(true)
            .accessibilityIgnoresInvertColors(true)
    }
}

/// Number, bar and caption for one battery reading. One accessibility element.
struct BatteryColumn: View {
    let cell: BatteryCellState
    let image: String
    var imageHeight: CGFloat = 92

    var body: some View {
        VStack(spacing: 6) {
            HardwareImage(name: image, height: imageHeight, dimmed: cell.isMissing)
            HStack(alignment: .firstTextBaseline, spacing: 1) {
                Text(cell.numberText)
                    .font(.system(.title, design: .default).weight(.semibold))
                    .monospacedDigit()
                    .contentTransition(.numericText())
                if !cell.isMissing {
                    Text("%").font(.subheadline.weight(.semibold))
                }
            }
            .foregroundStyle(cell.isLastKnown || cell.isMissing ? AuralisColor.tertiaryLabel : AuralisColor.label)
            BatteryBar(value: cell.value, low: cell.isLow, dim: cell.isLastKnown)
                .frame(width: 64)
            Text(cell.title).font(.footnote).foregroundStyle(AuralisColor.secondaryLabel)
            Text(cell.statusText ?? " ")
                .font(.caption)
                .foregroundStyle(cell.isLow ? AuralisColor.experimental : AuralisColor.tertiaryLabel)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(cell.accessibilityLabel)
    }
}

struct BatteryBar: View {
    let value: Int?
    var low = false
    var dim = false

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(AuralisColor.rail)
                Capsule()
                    .fill(low ? AuralisColor.experimental : AuralisColor.label)
                    .frame(width: geo.size.width * CGFloat(min(100, max(0, value ?? 0))) / 100)
                    .opacity(dim ? 0.35 : 1)
            }
        }
        .frame(height: 5)
        .accessibilityHidden(true)
    }
}

/// Left earbud, case and right earbud on the machined plate, with their readings.
struct HardwarePlate: View {
    let left: BatteryCellState
    let right: BatteryCellState
    let caseCell: BatteryCellState
    let finish: EarbudFinish
    let footer: String
    var stale = false
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            let columns = Group {
                BatteryColumn(cell: left, image: finish.bud(left: true))
                BatteryColumn(cell: caseCell, image: finish.caseImage(reported: !caseCell.isMissing), imageHeight: 76)
                BatteryColumn(cell: right, image: finish.bud(left: false))
            }
            if typeSize.isAccessibilitySize {
                VStack(spacing: 16) { columns }
            } else {
                HStack(alignment: .bottom, spacing: 4) { columns }
            }
            Divider().overlay(AuralisColor.separator)
            HStack(spacing: 6) {
                if stale {
                    Image(systemName: "clock.arrow.circlepath").accessibilityHidden(true)
                    Text(L("Showing the last reading.")).fontWeight(.semibold)
                }
                Text(footer)
            }
            .font(.footnote)
            .foregroundStyle(stale ? AuralisColor.experimental : AuralisColor.secondaryLabel)
            .accessibilityElement(children: .combine)
        }
        .padding(16)
        .background(AuralisColor.plate, in: RoundedRectangle(cornerRadius: AuralisMetrics.plateRadius, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: AuralisMetrics.plateRadius, style: .continuous)
            .strokeBorder(AuralisColor.highlight, lineWidth: 1))
    }
}

// MARK: - Material Keys

/// Four noise keys in a recessed rail; the selected key is machined metal. Becomes a list at
/// accessibility text sizes.
struct MaterialKeys: View {
    let modes: [NoiseMode]
    let selected: NoiseMode?
    var enabled = true
    let select: (NoiseMode) -> Void
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Group {
            if typeSize.isAccessibilitySize {
                VStack(spacing: 6) { ForEach(modes) { key($0, vertical: true) } }
            } else {
                HStack(spacing: 4) { ForEach(modes) { key($0, vertical: false) } }
            }
        }
        .padding(4)
        .background(AuralisColor.keyRail, in: RoundedRectangle(cornerRadius: AuralisMetrics.railRadius, style: .continuous))
        .animation(reduceMotion ? nil : Motion.smooth(duration: 0.25), value: selected)
        .opacity(enabled ? 1 : 0.55)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(L("Noise control"))
    }

    private func key(_ mode: NoiseMode, vertical: Bool) -> some View {
        let on = mode == selected
        return Button {
            Haptics.select()
            select(mode)
        } label: {
            Group {
                if vertical {
                    HStack(spacing: 12) {
                        glyph(mode)
                        Text(mode.longTitle).font(.body.weight(.semibold))
                        Spacer()
                        if on { Image(systemName: "checkmark") }
                    }
                    .padding(.horizontal, 14)
                } else {
                    VStack(spacing: 6) {
                        glyph(mode)
                        Text(mode.title).font(.footnote.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.75)
                    }
                }
            }
            .foregroundStyle(on ? AuralisColor.keyOnLabel : AuralisColor.secondaryLabel)
            .frame(maxWidth: .infinity, minHeight: AuralisMetrics.keyHeight)
            .background {
                if on {
                    RoundedRectangle(cornerRadius: AuralisMetrics.keyRadius, style: .continuous)
                        .fill(AuralisColor.keyOn)
                        .shadow(color: .black.opacity(0.25), radius: 4, y: 2)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(PressScaleStyle())
        .disabled(!enabled)
        .accessibilityLabel(mode.longTitle)
        .accessibilityAddTraits(on ? [.isSelected] : [])
    }

    private func glyph(_ mode: NoiseMode) -> some View {
        Image(mode.glyph).renderingMode(.template).resizable().scaledToFit().frame(width: 22, height: 22)
            .accessibilityHidden(true)
    }
}

/// Press feedback: scale 0.97, none with Reduce Motion.
struct PressScaleStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.97 : 1)
            .opacity(configuration.isPressed ? 0.9 : 1)
    }
}

// MARK: - Level steps

/// Discrete level, tap a segment to set it. Adjustable for VoiceOver ("3 of 5").
struct LevelSteps: View {
    let title: String
    let levels: Int
    let value: Int
    var enabled = true
    var showsHeader = true
    let set: (Int) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if showsHeader {
                HStack {
                    Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(AuralisColor.label)
                    Spacer()
                    Text(LevelText.of(value, levels: levels)).font(.subheadline).monospacedDigit()
                        .foregroundStyle(AuralisColor.secondaryLabel)
                }
            }
            HStack(spacing: 6) {
                ForEach(0..<max(levels, 1), id: \.self) { i in
                    Button { Haptics.select(); set(i) } label: {
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .fill(i <= value ? AuralisColor.accent : AuralisColor.rail)
                            .frame(height: 30)
                            .frame(maxWidth: .infinity, minHeight: AuralisMetrics.minTarget)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .disabled(!enabled)
                }
            }
            .opacity(enabled ? 1 : 0.5)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityValue(LevelText.of(value, levels: levels))
        .accessibilityAdjustableAction { direction in
            guard enabled else { return }
            switch direction {
            case .increment: if value < levels - 1 { set(value + 1) }
            case .decrement: if value > 0 { set(value - 1) }
            @unknown default: break
            }
        }
    }
}

// MARK: - Chips

struct Chip: View {
    let title: String
    let selected: Bool
    var enabled = true
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.subheadline.weight(selected ? .semibold : .regular))
                .lineLimit(1)
                .padding(.horizontal, 14)
                .frame(minHeight: 36)
                .foregroundStyle(selected ? AuralisColor.onAccent : AuralisColor.label)
                .background(selected ? AuralisColor.accent : AuralisColor.cell2, in: Capsule())
                .frame(minHeight: AuralisMetrics.minTarget)
                .contentShape(Rectangle())
        }
        .buttonStyle(PressScaleStyle())
        .disabled(!enabled)
        .accessibilityAddTraits(selected ? [.isSelected] : [])
    }
}

/// Wraps chips onto as many lines as needed.
struct FlowLayout: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? .infinity
        var x: CGFloat = 0, y: CGFloat = 0, rowHeight: CGFloat = 0, maxX: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x > 0, x + size.width > width { x = 0; y += rowHeight + spacing; rowHeight = 0 }
            x += size.width + spacing
            maxX = max(maxX, x - spacing)
            rowHeight = max(rowHeight, size.height)
        }
        return CGSize(width: proposal.width ?? maxX, height: y + rowHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, rowHeight: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x > bounds.minX, x + size.width > bounds.maxX { x = bounds.minX; y += rowHeight + spacing; rowHeight = 0 }
            view.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
    }
}

// MARK: - Quick tile

/// Home tile: label, value and an accessory. The whole tile is the hit area.
struct QuickTile<Accessory: View>: View {
    let title: String
    let value: String
    var subtitle: String? = nil
    var showsChevron = false
    var action: (() -> Void)? = nil
    @ViewBuilder var accessory: Accessory

    var body: some View {
        let content = VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(title).font(.footnote.weight(.semibold)).foregroundStyle(AuralisColor.secondaryLabel)
                Spacer(minLength: 4)
                if showsChevron {
                    Image(systemName: "chevron.right").font(.caption.weight(.semibold))
                        .foregroundStyle(AuralisColor.tertiaryLabel).accessibilityHidden(true)
                }
            }
            Text(value)
                .font(.title3.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(AuralisColor.label)
                .lineLimit(2)
                .minimumScaleFactor(0.8)
            if let subtitle {
                Text(subtitle).font(.footnote).foregroundStyle(AuralisColor.secondaryLabel).lineLimit(2)
            }
            Spacer(minLength: 0)
            accessory
        }
        .padding(14)
        .frame(maxWidth: .infinity, minHeight: AuralisMetrics.tileMinHeight, alignment: .topLeading)
        .background(AuralisColor.cell, in: RoundedRectangle(cornerRadius: AuralisMetrics.groupRadius, style: .continuous))
        .contentShape(RoundedRectangle(cornerRadius: AuralisMetrics.groupRadius, style: .continuous))

        if let action {
            Button(action: action) { content }.buttonStyle(PressScaleStyle())
        } else {
            content.accessibilityElement(children: .contain)
        }
    }
}

// MARK: - Empty state and toast

struct EmptyStateView: View {
    let symbol: String
    let title: String
    let message: String
    var actionTitle: String? = nil
    var action: (() -> Void)? = nil

    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: symbol).font(.largeTitle).foregroundStyle(AuralisColor.accent).accessibilityHidden(true)
            Text(title).font(.headline).foregroundStyle(AuralisColor.label).multilineTextAlignment(.center)
            Text(message).font(.footnote).foregroundStyle(AuralisColor.secondaryLabel).multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            if let actionTitle, let action {
                Button(actionTitle, action: action).buttonStyle(PrimaryButtonStyle()).padding(.top, 6)
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .contain)
    }
}

struct ToastView: View {
    let text: String
    var body: some View {
        Text(text)
            .font(.subheadline.weight(.semibold))
            .multilineTextAlignment(.center)
            .foregroundStyle(AuralisColor.label)
            .padding(.horizontal, 18)
            .padding(.vertical, 12)
            .background(AuralisColor.cell2, in: Capsule())
            .overlay(Capsule().strokeBorder(AuralisColor.glassBorder))
            .shadow(color: .black.opacity(0.2), radius: 12, y: 4)
            .padding(.horizontal, 24)
    }
}

/// Posts a VoiceOver announcement (status changes, toasts).
enum Announcer {
    static func say(_ text: String) {
        UIAccessibility.post(notification: .announcement, argument: text)
    }
}
