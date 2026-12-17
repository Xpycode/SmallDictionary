import Foundation
import ServiceManagement
import os

/// macOS owns the preference. Only an explicit change may register or unregister æsh.
actor LaunchAtLogin {
    struct State: Equatable, Sendable {
        var isChecked: Bool
        var canChange: Bool
        var message: String?
    }

    struct Backend: Sendable {
        let status: @Sendable () -> SMAppService.Status
        let setEnabled: @Sendable (Bool) throws -> Void
        let isWritableVolume: @Sendable (URL) -> Bool

        static let live = Backend(
            status: { SMAppService.mainApp.status },
            setEnabled: { enabled in
                if enabled {
                    try SMAppService.mainApp.register()
                } else {
                    try SMAppService.mainApp.unregister()
                }
            },
            isWritableVolume: { url in
                do {
                    return try url.resourceValues(forKeys: [.volumeIsReadOnlyKey]).volumeIsReadOnly == false
                } catch {
                    logger.error("Could not check the login item's volume (code \((error as NSError).code))")
                    return false
                }
            }
        )
    }

    private static let logger = Logger(subsystem: "com.lucesumbrarum.SmallDictionary", category: "LaunchAtLogin")
    private let backend: Backend
    private let bundleURL: URL

    init(backend: Backend = .live, bundleURL: URL = Bundle.main.bundleURL) {
        self.backend = backend
        self.bundleURL = bundleURL.standardizedFileURL
    }

    func state() -> State {
        let status = backend.status()
        // A pending login item is registered. Unchecking must still be able to remove it.
        let checked = status == .enabled || status == .requiresApproval
        guard bundleURL.pathExtension == "app",
              !bundleURL.pathComponents.contains("AppTranslocation"),
              backend.isWritableVolume(bundleURL) else {
            return State(isChecked: checked, canChange: false,
                         message: "Move æsh to Applications and reopen it to change this setting.")
        }
        switch status {
        case .notFound:
            return State(isChecked: false, canChange: false,
                         message: "macOS couldn’t find æsh. Reopen it from Applications and try again.")
        case .enabled, .notRegistered:
            return State(isChecked: checked, canChange: true, message: nil)
        case .requiresApproval:
            return State(isChecked: true, canChange: true,
                         message: "Allow æsh in System Settings under General → Login Items.")
        @unknown default:
            return State(isChecked: false, canChange: false, message: "Check Login Items in System Settings.")
        }
    }

    func setEnabled(_ enabled: Bool) -> State {
        let current = state()
        guard current.canChange, current.isChecked != enabled else { return current }
        do {
            try backend.setEnabled(enabled)
        } catch {
            Self.logger.error("Could not set launch at login to \(enabled) (code \((error as NSError).code))")
        }
        // Registration can require approval even when the call throws.
        var updated = state()
        if updated.canChange && updated.isChecked != enabled {
            updated.message = "Couldn’t change launch at login. Check Login Items in System Settings."
        }
        return updated
    }

    #if DEBUG
    static func inMemory() -> LaunchAtLogin {
        let status = OSAllocatedUnfairLock(initialState: SMAppService.Status.notRegistered)
        return LaunchAtLogin(
            backend: Backend(
                status: { status.withLock { $0 } },
                setEnabled: { enabled in status.withLock { $0 = enabled ? .enabled : .notRegistered } },
                isWritableVolume: { _ in true }
            ),
            bundleURL: URL(fileURLWithPath: "/Applications/æsh.app")
        )
    }
    #endif
}
