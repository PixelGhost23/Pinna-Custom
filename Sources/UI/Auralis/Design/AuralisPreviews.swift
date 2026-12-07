#if DEBUG
import SwiftUI

// Preview fixtures: the design-system components with plain values, no Bluetooth and no stores.
// Screens read the live AuralisModel, so they are checked on a device or simulator instead.

enum AuralisFixtures {
    static let fresh: Set<Int> = [BatteryMerge.left, BatteryMerge.right]
    static var left: BatteryCellState { BatteryCellState(part: .left, value: 82, fresh: fresh) }
    static var right: BatteryCellState { BatteryCellState(part: .right, value: 12, fresh: fresh) }
    static var caseMissing: BatteryCellState { BatteryCellState(part: .caseLevel, value: nil, fresh: fresh) }
    static var stale: BatteryCellState { BatteryCellState(part: .left, value: 64, fresh: []) }
}

struct AuralisComponents_Previews: PreviewProvider {
    static var previews: some View {
        Group {
            gallery.preferredColorScheme(.dark).previewDisplayName("Dark")
            gallery.preferredColorScheme(.light).previewDisplayName("Light")
            gallery.environment(\.dynamicTypeSize, .accessibility3).previewDisplayName("AX3")
        }
    }

    static var gallery: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: AuralisMetrics.sectionGap) {
                ConnectionBannerView(phase: .bluetoothOff, openSettings: {}, chooseEarbuds: {}, retry: {})
                HardwarePlate(left: AuralisFixtures.left, right: AuralisFixtures.right, caseCell: AuralisFixtures.caseMissing,
                              finish: .graphite, footer: "Updated just now", stale: false)
                HardwarePlate(left: AuralisFixtures.stale, right: AuralisFixtures.stale, caseCell: AuralisFixtures.caseMissing,
                              finish: .silver, footer: "Updated 6 min ago", stale: true)
                SectionHeader(title: "Noise control", status: "Sent")
                MaterialKeys(modes: NoiseMode.displayOrder, selected: .anc, enabled: true) { _ in }
                MaterialKeys(modes: NoiseMode.displayOrder, selected: nil, enabled: false) { _ in }
                AuralisCard { LevelSteps(title: "Ambient level", levels: 4, value: 2, enabled: true) { _ in } }
                EmptyStateView(symbol: "earbuds", title: "Add your earbuds", message: "Pair them in iOS Settings first.",
                               actionTitle: "Add earbuds") {}
                ToastView(text: "Not sent: earbuds aren't connected")
            }
            .padding(AuralisMetrics.margin)
        }
        .auralisScreen()
    }
}
#endif
