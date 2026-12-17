import SwiftUI
import AppKit

// MARK: - SettingsView
//
// Content of the self-managed settings window. Under LSUIElement the SwiftUI
// `Settings` scene is unreachable, so `SettingsWindowController` hosts this
// view in a plain NSWindow (LaunchAway pattern). The theme and Return key
// menus use the same AppKit control.
//
// Interactive controls are AppKit-backed (house rule): the recorder button
// lives in HotKeyRecorderView, the reset button in AppKitButton below. Static
// text is plain SwiftUI.

struct SettingsView: View {
    static let minimumSize = NSSize(width: 480, height: 645)
    /// First-open size; `SettingsWindowController` and the preview read it too.
    static let initialSize = NSSize(width: 520, height: 675)
    let loginService: LaunchAtLogin
    let supportActions: SupportActions
    let onHelp: () -> Void
    let onRestart: () -> Void
    let onQuit: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            shortcutSection

            HStack(spacing: 10) {
                Text("Return key")
                SettingsMenu(label: "Return key", choices: ReturnAction.allCases,
                             title: \.title, selection: AppSettings.shared.returnAction) {
                    AppSettings.shared.returnAction = $0
                }
                Text("Command-Return: \(AppSettings.shared.returnAction.alternate.title)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            HStack(spacing: 10) {
                Text("Theme")
                SettingsMenu(label: "Theme", choices: PanelTheme.allCases,
                             title: \.title, selection: AppSettings.shared.theme) {
                    AppSettings.shared.theme = $0
                }
            }

            LaunchAtLoginView(service: loginService)

            Divider()

            AboutView()

            SupportActionsView(actions: supportActions)

            HStack(spacing: 10) {
                Spacer(minLength: 0)
                AppKitButton(title: "Help", onClick: onHelp)
                    .help("Open offline Help (Command-Shift-Question Mark)")
                AppKitButton(title: "Restart", onClick: onRestart)
                AppKitButton(title: "Quit", onClick: onQuit)
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .frame(minWidth: Self.minimumSize.width, minHeight: Self.minimumSize.height)
    }

    // MARK: - Shortcut section

    private var shortcutSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Lookup shortcut")
                .font(.title3.weight(.semibold))

            HotKeyRecorderView()
            Text("Click the field or press Space when focused to change the shortcut. Press Escape to cancel.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

// MARK: - AppKitButton
// AppKit-backed push button (house pattern: NSButton via NSViewRepresentable,
// shared by Settings controls).

struct AppKitButton: NSViewRepresentable {
    let title: String
    let onClick: () -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeNSView(context: Context) -> NSButton {
        let button = NSButton(
            title: title,
            target: context.coordinator,
            action: #selector(Coordinator.clicked(_:))
        )
        button.bezelStyle = .rounded
        return button
    }

    func updateNSView(_ button: NSButton, context: Context) {
        context.coordinator.onClick = onClick
        if button.title != title {
            button.title = title
        }
    }

    // @MainActor: AppKit delivers target-action messages on the main thread,
    // so the coordinator can hold the callback without an isolation hop.
    @MainActor
    final class Coordinator: NSObject {
        var onClick: (() -> Void)?

        @objc func clicked(_ sender: NSButton) {
            onClick?()
        }
    }
}

// MARK: - Preview

#if DEBUG
#Preview {
    SettingsView(loginService: .inMemory(), supportActions: SupportActions(), onHelp: {}, onRestart: {}, onQuit: {})
        .frame(width: SettingsView.initialSize.width, height: SettingsView.initialSize.height)
}
#endif

private struct SettingsMenu<Choice>: NSViewRepresentable {
    let label: String
    let choices: [Choice]
    let title: KeyPath<Choice, String>
    let selection: Choice
    let onChange: (Choice) -> Void

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> NSPopUpButton {
        let menu = NSPopUpButton(frame: .zero, pullsDown: false)
        menu.addItems(withTitles: choices.map { $0[keyPath: title] })
        menu.setAccessibilityLabel(label)
        menu.target = context.coordinator
        menu.action = #selector(Coordinator.choose(_:))
        return menu
    }

    func updateNSView(_ menu: NSPopUpButton, context: Context) {
        menu.selectItem(withTitle: selection[keyPath: title])
        context.coordinator.select = { index in
            guard choices.indices.contains(index) else { return }
            onChange(choices[index])
        }
    }

    @MainActor
    final class Coordinator: NSObject {
        var select: ((Int) -> Void)?

        @objc func choose(_ menu: NSPopUpButton) {
            select?(menu.indexOfSelectedItem)
        }
    }
}
