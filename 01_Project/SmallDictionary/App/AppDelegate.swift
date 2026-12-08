import AppKit

// MARK: - AppDelegate
//
// Wave 4 owns the full runtime graph (hotkey -> panel -> lookup). At scaffold stage
// this only establishes the agent-app policy; every leaf added by waves 2-4 wires
// back into this graph via [weak self] closures.

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {

    // MARK: - Lifecycle

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Agent app: no Dock icon, no menu bar icon. .accessory is the correct
        // policy for LSUIElement apps.
        NSApp.setActivationPolicy(.accessory)
        NSLog("SmallDictionary: launched")
    }
}
