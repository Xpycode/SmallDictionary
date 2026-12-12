import SwiftUI
import AppKit

// MARK: - SettingsView
//
// Content of the self-managed settings window. Under LSUIElement the SwiftUI
// `Settings` scene is unreachable, so `SettingsWindowController` hosts this
// view in a plain NSWindow (LaunchAway pattern). Two sections: the lookup
// shortcut recorder and the About block.
//
// Interactive controls are AppKit-backed (house rule): the recorder button
// lives in HotKeyRecorderView, the reset button in AppKitButton below. Static
// text is plain SwiftUI.

struct SettingsView: View {

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            shortcutSection

            HStack(spacing: 10) {
                Text("Return key")
                ReturnActionMenu(selection: AppSettings.shared.returnAction)
                Text("Command-Return: \(AppSettings.shared.returnAction.alternate.title)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Divider()

            AboutView()

            Spacer(minLength: 0)
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .frame(minWidth: 480, minHeight: 470)
    }

    // MARK: - Shortcut section

    private var shortcutSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Lookup shortcut")
                .font(.title3.weight(.semibold))

            // House rule: UI copy spells out key names ("Escape"), never glyphs.
            Text("Press this keyboard combination in any application to summon the lookup panel. Click the field to change it; click again or press Escape to cancel.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            HotKeyRecorderView()

            AppKitButton(title: "Reset to Default (Option-Space)") {
                // Assignment flows through AppSettings: it persists the binding
                // and fires onHotKeyChange, which wave 4's AppDelegate uses to
                // re-register the Carbon hotkey.
                AppSettings.shared.hotKeyBinding = .defaultBinding
            }
        }
    }
}

// MARK: - AppKitButton
// AppKit-backed push button (house pattern: NSButton via NSViewRepresentable,
// same shape as HotKeyRecordButton in HotKeyRecorderView.swift).

private struct AppKitButton: NSViewRepresentable {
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

#Preview {
    SettingsView()
        .frame(width: 520, height: 460)
}

private struct ReturnActionMenu: NSViewRepresentable {
    let selection: ReturnAction

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> NSPopUpButton {
        let menu = NSPopUpButton(frame: .zero, pullsDown: false)
        menu.addItems(withTitles: ReturnAction.allCases.map(\.title))
        menu.setAccessibilityLabel("Return key")
        menu.target = context.coordinator
        menu.action = #selector(Coordinator.choose(_:))
        return menu
    }

    func updateNSView(_ menu: NSPopUpButton, context: Context) {
        menu.selectItem(withTitle: selection.title)
    }

    @MainActor
    final class Coordinator: NSObject {
        @objc func choose(_ menu: NSPopUpButton) {
            let actions = ReturnAction.allCases
            guard actions.indices.contains(menu.indexOfSelectedItem) else { return }
            AppSettings.shared.returnAction = actions[menu.indexOfSelectedItem]
        }
    }
}
