import SwiftUI

@main
struct PinnaApp: App {
    // The same shared instances as before; Auralis adds no second controller or store.
    @StateObject private var controller: BudsController
    @StateObject private var store: SettingsStore
    @StateObject private var model: AuralisModel
    @StateObject private var router: AuralisRouter

    init() {
        _controller = StateObject(wrappedValue: BudsController.shared)
        _store = StateObject(wrappedValue: SettingsStore.shared)
        _model = StateObject(wrappedValue: AuralisModel.shared)
        _router = StateObject(wrappedValue: AuralisRouter.shared)
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(controller)
                .environmentObject(store)
                .environmentObject(model)
                .environmentObject(router)
                .tint(AuralisColor.accent)
                .preferredColorScheme(model.appearance.colorScheme)
        }
    }
}

struct RootView: View {
    /// Unchanged key: people who finished onboarding in Pinna don't see it again.
    @AppStorage("pinna.onboarded") private var onboarded = false

    var body: some View {
        if onboarded {
            AuralisTabView()
        } else {
            OnboardingScreen { withAnimation(Motion.smooth) { onboarded = true } }
        }
    }
}
