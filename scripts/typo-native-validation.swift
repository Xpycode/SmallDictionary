// TS-3 isolated native edge-case harness. Launch only in the Atlas helper.
// Real production views and view model; injected pages deliberately do NOT test
// database ranking, production AppDelegate/panel lifecycle, hotkeys or clipboard.
import AppKit
import SwiftUI

/// Optional helper-owned evidence sink; never chooses a live default path.
final class HarnessEventLog: @unchecked Sendable {
    private let lock = NSLock()
    private var sequence = 0
    private let handle: FileHandle

    init(path: String) throws {
        guard path.hasPrefix("/") else {
            throw NSError(domain: "TypoNativeValidation", code: 1,
                userInfo: [NSLocalizedDescriptionKey: "TYPO_EVENT_LOG must be absolute"])
        }
        guard FileManager.default.createFile(atPath: path, contents: nil) else {
            throw NSError(domain: "TypoNativeValidation", code: 2,
                userInfo: [NSLocalizedDescriptionKey: "Cannot create event log at \(path)"])
        }
        handle = try FileHandle(forWritingTo: URL(fileURLWithPath: path))
    }

    func record(_ event: String, query: String, phase: String? = nil, generation: UInt64? = nil) {
        lock.lock()
        defer { lock.unlock() }
        sequence += 1
        var row: [String: Any] = ["sequence": sequence,
            "uptime_ns": DispatchTime.now().uptimeNanoseconds, "event": event, "query": query]
        if let phase { row["phase"] = phase }
        if let generation { row["generation"] = generation }
        do {
            var data = try JSONSerialization.data(withJSONObject: row, options: [.sortedKeys])
            data.append(0x0A)
            try handle.write(contentsOf: data)
            try handle.synchronize()
        } catch {
            fatalError("TS-3 event log write failed: \(error)")
        }
    }
}

@main
@MainActor
struct TypoNativeValidation {
    static func main() {
        let app = NSApplication.shared
        let delegate = HarnessDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.regular)
        withExtendedLifetime(delegate) { app.run() }
    }
}

@MainActor
final class HarnessDelegate: NSObject, NSApplicationDelegate {
    private var window: NSWindow?
    private var model: LookupViewModel?
    private var pasteboard: NSPasteboard?

    func applicationDidFinishLaunching(_ notification: Notification) {
        let arguments = ProcessInfo.processInfo.arguments
        func option(_ name: String) -> String? {
            guard let index = arguments.firstIndex(of: name), arguments.indices.contains(index + 1) else { return nil }
            return arguments[index + 1]
        }
        let scenario = option("--scenario") ?? ProcessInfo.processInfo.environment["TYPO_SCENARIO"] ?? "narrow"
        guard ["narrow", "unavailable", "pending"].contains(scenario) else {
            print("Unknown scenario: \(scenario)")
            NSApp.terminate(nil)
            return
        }
        let eventLog: HarnessEventLog?
        do {
            if scenario == "pending", let path = ProcessInfo.processInfo.environment["TYPO_EVENT_LOG"] {
                eventLog = try HarnessEventLog(path: path)
            } else { eventLog = nil }
        } catch {
            fatalError("TS-3 event log initialization failed: \(error)")
        }
        let appearance = option("--appearance") ?? ProcessInfo.processInfo.environment["TYPO_APPEARANCE"] ?? "light"
        NSApp.appearance = NSAppearance(named: appearance == "dark" ? .darkAqua : .aqua)
        let privatePasteboard = NSPasteboard.withUniqueName()
        pasteboard = privatePasteboard
        let words = ["Donaudampfschifffahrtsgesellschaft", "Rechtsschutzversicherungsgesetz", "Kraftfahrzeughaftpflichtversicherung"]
        let choices = words.map { SpellingSuggestion(fold: $0.lowercased(), headword: $0, lang: .german) }
        let model = LookupViewModel(store: DictionaryStore(), pasteboard: privatePasteboard, lookup: { query in
            if scenario == "unavailable" {
                return .databaseUnavailable(reason: "Injected missing dictionary fixture (native validation).")
            }
            if scenario == "pending" {
                eventLog?.record("lookup-start", query: query)
                // Detached delay intentionally delivers a stale page even when the
                // caller is cancelled, exercising the real VM's publication guard.
                await Task.detached {
                    do { try await Task.sleep(for: .seconds(2)) }
                    catch { print("Harness delay failed: \(error)") }
                }.value
                eventLog?.record("lookup-return", query: query)
            }
            if words.contains(query) {
                return .loaded([LookupResult(lang: .german, headword: query,
                    translations: ["Fixture translation"], maxScore: 1, relImportance: 1)])
            }
            return LookupPage(results: [], state: .noMatch, suggestions: choices)
        })
        self.model = model
        let size = scenario == "narrow" ? NSSize(width: 280, height: 240) : NSSize(width: 640, height: 320)
        let window = NSWindow(contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.titled, .closable], backing: .buffered, defer: false)
        window.title = "Typo Native Validation — \(scenario)"
        window.isReleasedWhenClosed = false
        let root = PanelRootView(viewModel: model, onConfirm: { [weak window] command in
            switch model.confirmAction(command: command, returnAction: AppSettings.shared.returnAction) {
            case .lookupStarted, .copyFailed, .ignored: break
            case .copiedAndDismiss, .dismiss:
                model.panelDidHide()
                window?.orderOut(nil)
            }
        }, onEscape: { [weak window] in
            eventLog?.record("escape-before", query: model.query,
                phase: String(describing: model.phase), generation: model.suggestionGeneration)
            let escapeAction = model.handleEscape()
            eventLog?.record("escape-after", query: model.query,
                phase: String(describing: model.phase), generation: model.suggestionGeneration)
            if escapeAction == .dismissPanel {
                model.panelDidHide()
                window?.orderOut(nil)
            }
        }, onOpenSettings: {})
        let hosting = NSHostingView(rootView: root)
        hosting.sizingOptions = []
        window.contentView = hosting
        window.setContentSize(size)
        self.window = window
        window.center()
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        model.query = scenario == "unavailable" ? "maintenancee" : "Donaudampfschifffahrtsgesellschaf"
        DispatchQueue.main.async {
            @MainActor func findField(_ view: NSView) -> PanelSearchField? {
                if let field = view as? PanelSearchField { return field }
                for child in view.subviews {
                    if let field = findField(child) { return field }
                }
                return nil
            }
            if let field = findField(hosting) { window.makeFirstResponder(field) }
        }
        print("scenario=\(scenario) appearance=\(appearance) viewport=\(Int(size.width))x\(Int(size.height)) privatePasteboard=\(privatePasteboard.name.rawValue)")
    }

    func applicationWillTerminate(_ notification: Notification) {
        model?.reset()
        pasteboard?.releaseGlobally()
    }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
}
