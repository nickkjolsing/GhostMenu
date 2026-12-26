import AppKit
import MenuBarCore
import SwiftUI

enum AppInformation {
    static let name = "GhostMenu"
    static let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String

    static func releaseNotesURL(for version: String?) -> URL {
        let releases = URL(string: "https://github.com/nickkjolsing/GhostMenu/releases")!
        guard let version else { return releases }
        return releases.appendingPathComponent("tag").appendingPathComponent("v\(version)")
    }
}

extension Color {
    /// Black on light, white on dark. The app has no other accent.
    static func ink(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color(white: 0.95) : Color(white: 0.11)
    }
}

/// App identity, updates, and the few preferences there are.
struct SettingsView<UpdateControl: View>: View {
    var version = AppInformation.version
    @Binding var launchAtLogin: Bool
    @Binding var shortcutEnabled: Bool
    @Binding var shortcut: Shortcut
    var isRecordingChanged: (Bool) -> Void = { _ in }
    var needsAccess = false
    var openAccessibilitySettings: () -> Void = {}
    var updateControl: UpdateControl
    @State private var shortcutProblem: String?

    var body: some View {
        VStack(spacing: 0) {
            hero.padding(.bottom, 24)
            SettingsSection("General") {
                if needsAccess {
                    AccessNotice(action: openAccessibilitySettings).padding(10)
                    SettingsDivider(inset: 0)
                }
                SettingsToggleRow(symbol: "power", title: "Open at Login", isOn: $launchAtLogin)
                SettingsDivider(inset: SettingsRow<EmptyView>.textInset)
                SettingsToggleRow(symbol: "keyboard", title: "Keyboard Shortcut",
                                  detail: "Show hidden apps from anywhere, then use the arrow keys and Return.",
                                  isOn: $shortcutEnabled)
                if shortcutEnabled {
                    SettingsDivider(inset: SettingsRow<EmptyView>.textInset)
                    SettingsRow(title: "Shortcut", detail: shortcutProblem ?? "Click to change it.") {
                        ShortcutRecorder(shortcut: $shortcut, isRecordingChanged: isRecordingChanged, problem: $shortcutProblem)
                    }
                    .padding(.leading, SettingsRow<EmptyView>.textInset - 12)
                }
            }
        }
        .padding(.horizontal, 22).padding(.top, 6).padding(.bottom, 22)
        .frame(width: 400)
        .fixedSize(horizontal: false, vertical: true)
        .background(Color(nsColor: .windowBackgroundColor))
    }

    private var hero: some View {
        VStack(spacing: 0) {
            AppIcon(side: 80).padding(.bottom, 4)
            Text(AppInformation.name).font(.system(size: 20, weight: .semibold, design: .rounded))
            HStack(spacing: 7) {
                Text(version.map { "Version \($0)" } ?? "Development build")
                Text("·").foregroundStyle(.tertiary)
                Link(destination: AppInformation.releaseNotesURL(for: version)) {
                    HStack(spacing: 3) {
                        Text("Release notes")
                        Image(systemName: "arrow.up.right").font(.system(size: 8, weight: .medium))
                    }
                }
                .buttonStyle(.plain)
            }
            .font(.system(size: 11))
            .foregroundStyle(.secondary)
            .padding(.top, 5)
            updateControl.padding(.top, 16)
        }
        .frame(maxWidth: .infinity)
    }
}

struct AppIcon: View {
    var side: CGFloat

    var body: some View {
        Image(nsImage: NSImage(size: NSSize(width: side, height: side), flipped: false) {
            Artwork.drawAppIcon(side: $0.width)
            return true
        })
        .accessibilityHidden(true)
    }
}

/// A titled, rounded group of rows.
struct SettingsSection<Content: View>: View {
    var title: String
    @ViewBuilder var content: () -> Content

    init(_ title: String, @ViewBuilder content: @escaping () -> Content) {
        self.title = title
        self.content = content
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(title)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.secondary)
                .padding(.leading, 12)
                .accessibilityAddTraits(.isHeader)
            VStack(spacing: 0, content: content)
                .background(.primary.opacity(0.035), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(.primary.opacity(0.08), lineWidth: 0.5))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// An icon, a title with optional explanation, and a trailing control.
struct SettingsRow<Accessory: View>: View {
    /// Where row text starts when the row has an icon; dependent rows indent to it.
    static var textInset: CGFloat { 12 + SettingsTile.side + 10 }

    var symbol: String?
    var tint: Color = .secondary
    var title: String
    var detail: String?
    @ViewBuilder var accessory: () -> Accessory

    var body: some View {
        HStack(alignment: .center, spacing: 10) {
            if let symbol {
                SettingsTile(symbol: symbol, tint: tint)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(size: 13))
                if let detail {
                    Text(detail)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            accessory()
        }
        .padding(.horizontal, 12).padding(.vertical, 10)
        .accessibilityElement(children: .combine)
    }
}

/// A switch row whose icon darkens while the setting is on.
struct SettingsToggleRow: View {
    var symbol: String?
    var title: String
    var detail: String?
    @Binding var isOn: Bool
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        SettingsRow(symbol: symbol, tint: isOn ? .ink(colorScheme) : .secondary,
                    title: title, detail: detail) {
            Toggle(title, isOn: $isOn)
                .labelsHidden()
                .toggleStyle(InkSwitchStyle())
        }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.18), value: isOn)
    }
}

/// A small switch whose knob contrasts with it, which a tinted system switch can't do in white.
private struct InkSwitchStyle: ToggleStyle {
    @Environment(\.colorScheme) private var colorScheme

    func makeBody(configuration: Configuration) -> some View {
        Button { configuration.isOn.toggle() } label: {
            Capsule()
                .fill(configuration.isOn ? Color.ink(colorScheme) : .primary.opacity(0.18))
                .frame(width: 32, height: 19)
                .overlay(alignment: configuration.isOn ? .trailing : .leading) {
                    Circle()
                        .fill(configuration.isOn && colorScheme == .dark ? Color(white: 0.11) : .white)
                        .shadow(color: .black.opacity(0.2), radius: 1, y: 0.5)
                        .padding(2)
                }
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityRepresentation { Toggle(isOn: configuration.$isOn) { configuration.label } }
    }
}

struct SettingsTile: View {
    static let side: CGFloat = 26
    var symbol: String
    var tint: Color

    var body: some View {
        RoundedRectangle(cornerRadius: 7, style: .continuous)
            .fill(tint.opacity(0.13))
            .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous)
                .strokeBorder(tint.opacity(0.10), lineWidth: 0.5))
            .overlay(Image(systemName: symbol).font(.system(size: 12, weight: .medium)).foregroundStyle(tint))
            .frame(width: Self.side, height: Self.side)
            .accessibilityHidden(true)
    }
}

struct SettingsDivider: View {
    var inset: CGFloat = 12

    var body: some View {
        Rectangle().fill(.primary.opacity(0.07)).frame(height: 0.5)
            .padding(.leading, inset)
    }
}

private struct AccessNotice: View {
    var action: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "lock.shield")
                .font(.system(size: 13))
                .foregroundStyle(.orange)
                .accessibilityHidden(true)
            Text("Naming and opening hidden apps needs Accessibility access.")
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
            Button("Open Settings", action: action)
                .buttonStyle(InfoUpdateButtonStyle(compact: true))
                .fixedSize()
        }
        .padding(.horizontal, 10).padding(.vertical, 8)
        .background(Color.orange.opacity(0.07), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }
}

// MARK: - Update button

struct InfoUpdateButton: View {
    var isEnabled = true
    var action: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var angle = 0.0

    var body: some View {
        Button {
            if !reduceMotion {
                withAnimation(.timingCurve(0.22, 0.7, 0.25, 1, duration: 0.7)) {
                    angle += 360
                }
            }
            action()
        } label: {
            InfoUpdateButtonLabel(angle: angle)
        }
        .buttonStyle(InfoUpdateButtonStyle())
        .disabled(!isEnabled)
    }
}

struct InfoUpdateButtonLabel: View {
    var angle = 0.0

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "arrow.triangle.2.circlepath")
                .rotationEffect(.degrees(angle))
                .accessibilityHidden(true)
            Text("Check for Updates")
        }
    }
}

/// A soft press and a small spring back, with the layout kept still.
struct InfoUpdateButtonStyle: ButtonStyle {
    var compact = false
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        let ink = Color.ink(colorScheme)
        configuration.label
            .font(.system(size: 11, weight: .medium, design: .rounded))
            .foregroundStyle(ink)
            .padding(.horizontal, compact ? 10 : 13).padding(.vertical, compact ? 5 : 9)
            .background(ink.opacity(0.08), in: Capsule())
            .overlay(Capsule().strokeBorder(ink.opacity(0.10), lineWidth: 0.5))
            .contentShape(Capsule())
            .opacity(isEnabled ? (configuration.isPressed ? 0.85 : 1) : 0.45)
            .scaleEffect(!reduceMotion && configuration.isPressed ? 0.975 : 1)
            .animation(reduceMotion ? nil : .spring(response: 0.28, dampingFraction: 0.72),
                       value: configuration.isPressed)
    }
}

// MARK: - Window

@MainActor
final class AppWindowController {
    static let settings = AppWindowController(title: "\(AppInformation.name) Settings")
    static let welcome = AppWindowController(title: "Welcome to \(AppInformation.name)")
    private let title: String
    private var window: NSWindow?

    private init(title: String) { self.title = title }

    func close() { window?.close() }

    func show(content: @autoclosure () -> some View) {
        if window == nil {
            let hosting = NSHostingController(rootView: content())
            // The window follows the content's height as rows appear and disappear.
            hosting.sizingOptions = [.preferredContentSize]
            let window = AppWindow(contentViewController: hosting)
            window.styleMask = [.titled, .closable]
            window.title = title
            window.titleVisibility = .hidden
            window.titlebarAppearsTransparent = true
            window.isMovableByWindowBackground = true
            window.isReleasedWhenClosed = false
            window.center()
            self.window = window
        }
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }
}

private final class AppWindow: NSWindow {
    override func cancelOperation(_ sender: Any?) { close() }
}
