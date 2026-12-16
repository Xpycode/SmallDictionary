import AppKit
import os

// MARK: - AppDelegate
//
// Owns the full runtime graph (hotkey -> panel -> lookup -> settings):
//
//   HotKeyService ──toggle──▶ LookupPanelController ──hosts──▶ PanelRootView
//        ▲                          │ onDismiss                 (SearchField /
//        │ rebind                    ▼                          ResultsList /
//   AppSettings.registerShortcut   viewModel.panelDidHide()      EmptyStateView)
//        ▲
//   SettingsWindowController (recorder writes AppSettings.shared directly)
//
// Every leaf added by waves 2-3 wires back into this graph via [weak self]
// closures; the graph objects themselves are lazy so application launch stays
// cheap and the closures can reference the not-yet-created siblings through
// self.

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {

    private static let logger = Logger(
        subsystem: "com.lucesumbrarum.SmallDictionary",
        category: "AppDelegate"
    )

    // MARK: - Runtime graph

    /// Search state shared by the panel views for this process lifetime.
    private lazy var viewModel = LookupViewModel(
        store: DictionaryStore(),
        wordInfoProvider: Bundle.main.url(forResource: "WordInfo", withExtension: "sqlite3")
            .map { WordInfoStore(databaseURL: $0) }
    )

    /// The single settings window (created on first show()).
    private lazy var settingsWindowController = SettingsWindowController()

    /// The lookup panel. Closures route through self (weakly) so the panel,
    /// settings window and view model are created lazily and never retain
    /// each other in a cycle.
    private lazy var panelController: LookupPanelController = {
        // Height relay: the root view reports its desired height at
        // construction time, before the controller exists. The relay buffers
        // the first report, then forwards every later one to the controller's
        // top-anchored resize.
        let heightRelay = PanelHeightRelay()
        let controller = LookupPanelController(content: PanelRootView(
            viewModel: viewModel,
            onConfirm: { [weak self] command in
                guard let self else { return }
                switch self.viewModel.confirmAction(command: command, returnAction: AppSettings.shared.returnAction) {
                case .copiedAndDismiss, .dismiss:
                    self.panelController.dismiss()
                case .lookupStarted, .copyFailed, .ignored:
                    break
                }
            },
            onEscape: { [weak self] in
                guard let self else { return }
                if self.viewModel.handleEscape() == .dismissPanel {
                    self.panelController.dismiss()
                }
            },
            onOpenSettings: { [weak self] in
                // The settings window takes key focus (its recorder needs a
                // key window), so the lookup panel gets out of the way.
                // Release the nonactivating panel's key focus before handing
                // activation to the ordinary Settings window.
                self?.panelController.dismiss()
                self?.settingsWindowController.show()
            },
            onHeightChange: { heightRelay.send($0) }
        ))
        heightRelay.attach { [weak controller] height in
            controller?.setContentHeight(height)
        }
        // Every hide route retains search and clears only transient feedback.
        controller.onDismiss = { [weak viewModel] in viewModel?.panelDidHide() }
        return controller
    }()

    private let hotKeyService = HotKeyService()

    // MARK: - Lifecycle

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Agent app: no Dock icon, no menu bar icon. .accessory is the correct
        // policy for LSUIElement apps.
        NSApp.setActivationPolicy(.accessory)

        #if DEBUG
        // Per-process visual validation without changing the helper login's
        // shared appearance preferences or adding a production setting.
        switch ProcessInfo.processInfo.environment["SMALLDICTIONARY_TEST_APPEARANCE"] {
        case "dark": NSApp.appearance = NSAppearance(named: .darkAqua)
        case "light": NSApp.appearance = NSAppearance(named: .aqua)
        default: break
        }
        #endif

        // Materialize the panel graph before the first hotkey can fire.
        _ = panelController

        // Register the saved hotkey (fallback to default on failure), then
        // keep the registration in sync with Settings changes. RegisterEventHotKey
        // returns noErr even on silent conflicts, so failures here are rare —
        // but a binding that cannot register at all must not leave the app
        // without a summon hotkey.
        registerHotKey(AppSettings.shared.hotKeyBinding)
        AppSettings.shared.registerShortcut = { [weak self] binding in
            guard let self else { throw CocoaError(.userCancelled) }
            try self.hotKeyService.rebind(binding) { [weak self] in
                self?.panelController.toggle()
            }
        }

        #if DEBUG
        // Atlas runs in an isolated login where the global shortcut may be occupied.
        if ProcessInfo.processInfo.environment["SMALLDICTIONARY_TEST_SHOW_PANEL"] == "1" {
            panelController.toggle()
        }
        #endif

        if ProcessInfo.processInfo.arguments.contains(SettingsWindowController.restartArgument) {
            settingsWindowController.show()
        }
        Self.logger.info("SmallDictionary launched.")
    }

    func applicationWillTerminate(_ notification: Notification) {
        // Carbon hotkeys must be unregistered explicitly — a @MainActor
        // class's nonisolated deinit cannot touch the non-Sendable Carbon
        // refs (see HotKeyService).
        hotKeyService.unregister()
        panelController.dismiss()
    }

    // MARK: - Hotkey wiring

    /// (Re)binds the global hotkey. On failure — structurally invalid saved
    /// binding or a Carbon registration error — falls back to the default
    /// Option-Space so the panel always stays summonable; errors are logged
    /// with context, never swallowed.
    private func registerHotKey(_ binding: HotKeyBinding) {
        do {
            try hotKeyService.register(binding) { [weak self] in
                self?.panelController.toggle()
            }
        } catch {
            Self.logger.error(
                "Hotkey (keyCode \(binding.keyCode), modifiers \(binding.modifiers)) failed to register: \(String(describing: error)). Falling back to the default (Option-Space)."
            )
            do {
                try hotKeyService.register(.defaultBinding) { [weak self] in
                    self?.panelController.toggle()
                }
            } catch {
                Self.logger.error(
                    "The default hotkey also failed to register: \(String(describing: error)). The panel can no longer be summoned by keyboard."
                )
            }
        }
    }
}
