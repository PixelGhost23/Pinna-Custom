import SwiftUI

/// First run, three steps. Shown once: completion sets the existing `pinna.onboarded` key, so
/// people who onboarded in Pinna don't see it again.
struct OnboardingScreen: View {
    let finish: () -> Void
    @State private var page = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private struct Page {
        let symbol: String?
        let title: String
        let text: String
    }

    private let pages = [
        Page(symbol: nil, title: L("Welcome to Auralis"),
             text: L("An independent companion for Galaxy Buds4 Pro: battery, noise control, sound and controls on your iPhone.")),
        Page(symbol: "iphone.radiowaves.left.and.right", title: L("Pair them as usual"),
             text: L("Connect your earbuds in Settings → Bluetooth. Auralis then finds them on its own, no extra pairing.")),
        Page(symbol: "paperplane", title: L("How it works"),
             text: L("Auralis sends settings to your earbuds. The earbuds don't report their state back over Bluetooth LE, so the app shows what you set last.")),
    ]

    var body: some View {
        VStack(spacing: 24) {
            TabView(selection: $page) {
                ForEach(pages.indices, id: \.self) { i in
                    ScrollView {
                        VStack(spacing: 22) {
                            Group {
                                if let symbol = pages[i].symbol {
                                    Image(systemName: symbol)
                                        .font(.system(size: 56, weight: .medium))
                                        .foregroundStyle(AuralisColor.accent)
                                        .frame(width: 120, height: 120)
                                        .background(AuralisColor.cell, in: RoundedRectangle(cornerRadius: 32, style: .continuous))
                                } else {
                                    Image("AuralisSymbol").resizable().scaledToFit().frame(width: 120, height: 120)
                                }
                            }
                            .accessibilityHidden(true)
                            .padding(.top, 60)
                            Text(pages[i].title)
                                .font(.largeTitle.bold())
                                .foregroundStyle(AuralisColor.label)
                                .multilineTextAlignment(.center)
                                .accessibilityAddTraits(.isHeader)
                            Text(pages[i].text)
                                .font(.body)
                                .foregroundStyle(AuralisColor.secondaryLabel)
                                .multilineTextAlignment(.center)
                                .padding(.horizontal, 32)
                        }
                        .frame(maxWidth: .infinity)
                    }
                    .tag(i)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .always))
            .indexViewStyle(.page(backgroundDisplayMode: .always))

            VStack(spacing: 10) {
                Button {
                    Haptics.tap()
                    if page < pages.count - 1 {
                        if reduceMotion { page += 1 } else { withAnimation { page += 1 } }
                    } else {
                        finish()
                    }
                } label: {
                    Text(page < pages.count - 1 ? L("Continue") : L("Get started"))
                }
                .buttonStyle(PrimaryButtonStyle())
                Text(L("Auralis is an independent app. It isn't made, endorsed or supported by Samsung."))
                    .font(.footnote)
                    .foregroundStyle(AuralisColor.tertiaryLabel)
                    .multilineTextAlignment(.center)
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 20)
        }
        .auralisScreen()
    }
}
