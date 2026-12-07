import SwiftUI

/// Selected tab and one navigation path per tab, so switching tabs never loses your place.
/// Widgets and the Live Activity deep-link through `handle(_:)` (`auralis://sound/eq`).
final class AuralisRouter: ObservableObject {
    static let shared = AuralisRouter()

    @Published var tab: AuralisTab = .home
    @Published var paths: [AuralisTab: [Route]] = [:]

    /// Tab selection; choosing the selected tab again returns it to its root, as in iOS apps.
    var selection: Binding<AuralisTab> {
        Binding(get: { self.tab }, set: { new in
            if new == self.tab { self.paths[new] = [] }
            self.tab = new
        })
    }

    func path(_ tab: AuralisTab) -> Binding<[Route]> {
        Binding(get: { self.paths[tab] ?? [] }, set: { self.paths[tab] = $0 })
    }

    func push(_ route: Route) { paths[tab, default: []].append(route) }

    func open(_ tab: AuralisTab, _ routes: [Route] = []) {
        self.tab = tab
        paths[tab] = routes
    }

    @discardableResult
    func handle(_ url: URL) -> Bool {
        guard let link = DeepLink.parse(url) else { return false }
        open(link.tab, link.path)
        return true
    }
}

/// The five-tab Auralis shell: system tab bar (Liquid Glass on iOS 26), one NavigationStack per tab.
struct AuralisTabView: View {
    @EnvironmentObject private var model: AuralisModel
    @EnvironmentObject private var router: AuralisRouter
    @SceneStorage("auralis.tab") private var storedTab = AuralisTab.home.rawValue
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TabView(selection: router.selection) {
            stack(.home) { HomeScreen() }
                .tabItem { Label(L("Home"), systemImage: "house") }
                .tag(AuralisTab.home)
            stack(.sound) { SoundScreen() }
                .tabItem { Label(L("Sound"), systemImage: "waveform") }
                .tag(AuralisTab.sound)
            stack(.controls) { ControlsScreen() }
                .tabItem { Label(L("Controls"), systemImage: "hand.raised") }
                .tag(AuralisTab.controls)
            stack(.battery) { BatteryScreen() }
                .tabItem { Label(L("Battery"), systemImage: "battery.75percent") }
                .tag(AuralisTab.battery)
            stack(.settings) { SettingsScreen() }
                .tabItem { Label(L("Settings"), systemImage: "gearshape") }
                .tag(AuralisTab.settings)
        }
        .tint(AuralisColor.accent)
        .overlay(alignment: .bottom) {
            if let toast = model.toast {
                ToastView(text: toast)
                    .padding(.bottom, 96)
                    .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
                    .allowsHitTesting(false)
            }
        }
        .animation(reduceMotion ? nil : Motion.smooth(duration: 0.3), value: model.toast)
        .sheet(isPresented: $model.showAddEarbuds) { AddEarbudsSheet() }
        .onOpenURL { router.handle($0) }
        .onAppear { if let saved = AuralisTab(rawValue: storedTab) { router.tab = saved } }
        .onValueChange(of: router.tab) { storedTab = $0.rawValue }
    }

    private func stack<Root: View>(_ tab: AuralisTab, @ViewBuilder root: () -> Root) -> some View {
        NavigationStack(path: router.path(tab)) {
            root().navigationDestination(for: Route.self) { RouteDestination(route: $0) }
        }
    }
}

/// Screen for each pushed route.
struct RouteDestination: View {
    let route: Route

    var body: some View {
        switch route {
        case .eqEditor(let id): EQEditorScreen(presetID: id)
        case .presets: PresetsScreen()
        case .profiles: ProfilesScreen()
        case .profileEditor(let id): ProfileEditorScreen(profileID: id)
        case .ambient: AmbientScreen()
        case .noiseSettings: NoiseSettingsScreen()
        case .gestures: GesturesScreen()
        case .find: FindScreen()
        case .batteryHistory: BatteryHistoryScreen()
        case .notifications: NotificationsScreen()
        case .devices: DevicesScreen()
        case .appearance: AppearanceScreen()
        case .widgets: WidgetsScreen()
        case .developer: DeveloperScreen()
        case .lab: HardwareLabScreen()
        case .diagnostics: DiagnosticsScreen()
        case .about: AboutScreen()
        case .licences: LicencesScreen()
        }
    }
}
