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

    private let personalStore = PersonalDictionaryStore()
    private lazy var personalEditor: PersonalDictionaryEditor = {
        let editor = PersonalDictionaryEditor(store: personalStore)
        editor.onChange = { [weak self] in self?.viewModel.refreshLookup() }
        editor.onMissSaved = { [weak self] miss, entry in
            self?.viewModel.refreshAfterMissSave(miss, entry: entry)
        }
        return editor
    }()

    /// Search state shared by the panel views for this process lifetime.
    private lazy var viewModel = LookupViewModel(
        store: dictionaryStore(),
        wordInfoProvider: Bundle.main.url(forResource: "WordInfo", withExtension: "sqlite3")
            .map { WordInfoStore(databaseURL: $0) }
    )

    private func dictionaryStore() -> DictionaryStore {
        #if DEBUG
        if ProcessInfo.processInfo.environment["SMALLDICTIONARY_TEST_MISSING_DATABASE"] == "1" {
            return DictionaryStore(databaseURL: Bundle.main.bundleURL.appendingPathComponent("Missing.sqlite3"))
        }
        #endif
        return DictionaryStore(personalStore: personalStore)
    }

    private var welcomeWindow: WelcomeWindow?
    private lazy var helpWindowController = HelpWindowController()
    private lazy var settingsWindowController = SettingsWindowController(
        onHelp: { [weak self] in self?.helpWindowController.show() },
        makeSupportActions: Self.supportActions
    )

    private static func supportActions() -> SupportActions {
        #if DEBUG
        // Atlas check of the inline Copy Link / Try Again recovery.
        if ProcessInfo.processInfo.environment["SMALLDICTIONARY_TEST_SUPPORT_OPEN_FAILURE"] == "1" {
            return SupportActions(opener: FailingURLOpener())
        }
        #endif
        return SupportActions()
    }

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
            onPersonalEntry: { [weak self] in self?.openPersonalDictionary($0) },
            onHeightChange: { heightRelay.send($0) }
        ), onBack: { [weak self] in self?.viewModel.goBack() ?? false },
           onPersonalDictionary: { [weak self] in self?.openPersonalDictionary(nil) }, onHelp: { [weak self] in
            self?.panelController.dismiss()
            self?.helpWindowController.show()
        })
        heightRelay.attach { [weak controller] height in
            controller?.setContentHeight(height)
        }
        // Every hide route retains search and clears only transient feedback.
        controller.onDismiss = { [weak viewModel] in viewModel?.panelDidHide() }
        return controller
    }()

    private func openPersonalDictionary(_ request: PersonalEditorRequest?) {
        panelController.dismiss()
        personalEditor.show(request: request) { [weak self] in self?.panelController.summon() }
    }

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

        AppSettings.shared.registerShortcut = { [weak self] binding in
            guard let self else { throw CocoaError(.userCancelled) }
            try self.hotKeyService.rebind(binding) { [weak self] in
                self?.dismissWelcome()
                self?.panelController.toggle()
            }
        }

        startShortcut()

        if AppSettings.shared.shortcutRecovery != nil ||
            ProcessInfo.processInfo.arguments.contains(SettingsWindowController.restartArgument) {
            settingsWindowController.show()
        } else if let binding = AppSettings.shared.takeWelcomeShortcut() {
            welcomeWindow = WelcomeWindow(binding: binding)
            welcomeWindow?.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
        }
        #if DEBUG
        if ProcessInfo.processInfo.environment["SMALLDICTIONARY_TEST_SHOW_PANEL"] == "1",
           !settingsWindowController.isVisible, welcomeWindow == nil {
            panelController.summon()
        }
        #endif
        Self.logger.info("SmallDictionary launched.")
    }

    func applicationWillTerminate(_ notification: Notification) {
        // Carbon hotkeys must be unregistered explicitly — a @MainActor
        // class's nonisolated deinit cannot touch the non-Sendable Carbon
        // refs (see HotKeyService).
        hotKeyService.unregister()
        panelController.dismiss()
    }

    private func startShortcut() {
        #if DEBUG
        // Simulate launch failure in Atlas without occupying a system shortcut.
        // Restore the real registrar before Settings offers a retry.
        let registrar = AppSettings.shared.registerShortcut
        defer { AppSettings.shared.registerShortcut = registrar }
        if !ProcessInfo.processInfo.arguments.contains(SettingsWindowController.restartArgument),
           let failure = ProcessInfo.processInfo.environment["SMALLDICTIONARY_TEST_SHORTCUT_FAILURE"] {
            AppSettings.shared.registerShortcut = { binding in
                if failure == "1" || (failure == "saved" && binding != .defaultBinding) {
                    throw HotKeyError.registrationFailed(-1)
                }
                try registrar?(binding)
            }
        }
        #endif
        AppSettings.shared.startShortcut(otherCopy: runningCopy())
    }

    // Both names use the same bundle identifier. Do not rely on Carbon
    // reporting a conflict or terminate another process during an upgrade.
    private func runningCopy() -> AppSettings.OtherCopy? {
        guard let identifier = Bundle.main.bundleIdentifier else { return nil }
        let peers = NSRunningApplication.runningApplications(withBundleIdentifier: identifier)
            .filter { $0.processIdentifier != ProcessInfo.processInfo.processIdentifier && !$0.isTerminated }
        if peers.contains(where: { $0.executableURL?.lastPathComponent == "SmallDictionary" }) {
            return .smallDictionary
        }
        return peers.isEmpty ? nil : .ash
    }

    private func dismissWelcome() {
        welcomeWindow?.close()
        welcomeWindow = nil
    }

    // Finder remains a route back to Settings even if Carbon silently
    // accepts a shortcut owned by another app.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        dismissWelcome()
        panelController.dismiss()
        settingsWindowController.show()
        return false
    }
}

#if DEBUG
/// Simulates macOS refusing to open a support link (Debug launch variable only).
@MainActor
private struct FailingURLOpener: URLOpening {
    func open(_ url: URL) -> Bool { false }
}
#endif
