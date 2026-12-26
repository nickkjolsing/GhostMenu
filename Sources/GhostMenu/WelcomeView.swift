import SwiftUI

/// Shown once. Says what the app does, and asks for the one permission it needs.
struct WelcomeView: View {
    var hasAccess: Bool
    @Binding var launchAtLogin: Bool
    var openAccessibilitySettings: () -> Void = {}
    var done: () -> Void = {}
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        VStack(spacing: 0) {
            AppIcon(side: 96).padding(.bottom, 8)
            Text("Welcome to \(AppInformation.name)").font(.system(size: 22, weight: .semibold, design: .rounded))
            Text("When your menu bar is full, macOS hides apps behind the notch. The ghost counts them, and a click brings them back.")
                .font(.system(size: 13))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 8).padding(.horizontal, 14).padding(.bottom, 22)
            SettingsSection("Set Up") {
                SettingsRow(symbol: hasAccess ? "checkmark" : "hand.raised", tint: hasAccess ? .ink(colorScheme) : .secondary,
                            title: "Accessibility",
                            detail: hasAccess ? "Allowed. The ghost can see and open hidden apps."
                                : "Needed to name and open hidden apps. Your screen and typing are never recorded.") {
                    if !hasAccess {
                        Button("Allow…", action: openAccessibilitySettings)
                            .buttonStyle(InfoUpdateButtonStyle(compact: true))
                            .fixedSize()
                    }
                }
                SettingsDivider(inset: SettingsRow<EmptyView>.textInset)
                SettingsToggleRow(symbol: "power", title: "Open at Login", detail: "So the ghost is there after a restart.",
                                  isOn: $launchAtLogin)
            }
            Button(hasAccess ? "Show My Hidden Apps" : "Not Now", action: done)
                .buttonStyle(ProminentButtonStyle(isFilled: hasAccess))
                .keyboardShortcut(.defaultAction)
                .padding(.top, 22)
        }
        .padding(.horizontal, 22).padding(.top, 6).padding(.bottom, 22)
        .frame(width: 400)
        .fixedSize(horizontal: false, vertical: true)
        .background(Color(nsColor: .windowBackgroundColor))
    }
}

private struct ProminentButtonStyle: ButtonStyle {
    var isFilled: Bool
    @Environment(\.colorScheme) private var colorScheme

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13, weight: .semibold, design: .rounded))
            .foregroundStyle(isFilled ? Color.ink(colorScheme == .dark ? .light : .dark) : .secondary)
            .padding(.horizontal, 20).padding(.vertical, 9)
            .background(isFilled ? Color.ink(colorScheme) : .primary.opacity(0.06), in: Capsule())
            .contentShape(Capsule())
            .opacity(configuration.isPressed ? 0.8 : 1)
    }
}
