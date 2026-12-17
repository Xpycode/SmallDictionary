import Foundation
import Carbon.HIToolbox
import os

// MARK: - HotKeyBinding
// A Carbon hotkey descriptor: keyCode is an HIToolbox virtual-key constant (e.g. kVK_Space = 49),
// modifiers is a Carbon event modifier mask (e.g. optionKey).

struct HotKeyBinding: Equatable, Sendable {
    var keyCode: UInt32
    var modifiers: UInt32

    /// Default: Option-Space. (SmallDictionary is non-sandboxed, so an
    /// option-only global shortcut registers fine — LaunchAway, which is
    /// sandboxed, had to default to Option-Command-Space.)
    static let defaultBinding = HotKeyBinding(
        keyCode: UInt32(kVK_Space),
        modifiers: UInt32(optionKey)
    )

    /// The Carbon modifier bits a hotkey can meaningfully carry. Everything else
    /// (alphaLock, side-specific flags, Carbon-internal bits) is stripped by
    /// `normalized` — a binding recorded with Caps Lock on must still match when
    /// Caps Lock is off. Lives here, not on HotKeyService, so the nonisolated
    /// struct never has to reach into the @MainActor service.
    static let significantModifiers: UInt32 =
        UInt32(cmdKey | optionKey | controlKey | shiftKey)

    /// Binding with all non-significant modifier bits stripped.
    var normalized: HotKeyBinding {
        HotKeyBinding(
            keyCode: keyCode,
            modifiers: modifiers & Self.significantModifiers
        )
    }
}

enum PanelTheme: String, CaseIterable, Sendable {
    case indigoBookmark, bookSpine, languagePair

    var title: String {
        switch self {
        case .indigoBookmark: "Indigo bookmark"
        case .bookSpine: "Book spine"
        case .languagePair: "Language pair"
        }
    }
}

// MARK: - UserDefaults keys

private enum SettingsKey {
    static let didShowWelcome = "didShowWelcome"
    static let theme = "panelTheme"
    static let returnAction = "returnAction"
    static let hotKeyCode      = "hotKeyCode"
    static let hotKeyModifiers = "hotKeyModifiers"
}

// MARK: - AppSettings
// @Observable singleton, main-actor bound, UserDefaults-backed.
// Settings registers a proposed binding before persisting it.

@Observable
@MainActor
final class AppSettings {
    #if DEBUG
    // A repeatable first-run profile for the helper. Never use a supplied live domain.
    static let testProfile = ProcessInfo.processInfo.environment["SMALLDICTIONARY_TEST_PROFILE"]
        .flatMap(UUID.init(uuidString:))
    #endif

    static let shared: AppSettings = {
        #if DEBUG
        if let testProfile {
            let suite = "com.lucesumbrarum.SmallDictionary.Tests.\(testProfile.uuidString)"
            guard let defaults = UserDefaults(suiteName: suite) else {
                preconditionFailure("Cannot create isolated test defaults")
            }
            return AppSettings(defaults: defaults)
        }
        #endif
        return AppSettings()
    }()

    enum OtherCopy {
        case smallDictionary, ash
    }

    enum ShortcutRecovery: Equatable {
        case usingDefault, unavailable
        case otherCopy(OtherCopy)

        var message: String {
            switch self {
            case .usingDefault:
                "Your saved shortcut is unavailable. Use Option-Space for now or choose another shortcut."
            case .unavailable:
                "No lookup shortcut is active. Choose another shortcut above."
            case .otherCopy(.smallDictionary):
                "SmallDictionary is running. Quit it in Activity Monitor, then click Restart below."
            case .otherCopy(.ash):
                "Another copy of æsh is running. Quit this copy or close the other one and click Restart."
            }
        }
    }

    // A fallback applies only to this launch. Only the recorder may save a replacement.
    private(set) var shortcutRecovery: ShortcutRecovery?

    @ObservationIgnored private var registeredAtStartup: HotKeyBinding?

    func startShortcut(otherCopy: OtherCopy? = nil) {
        registeredAtStartup = nil
        // The two products share a defaults domain. Restart after the old
        // process exits to read its final preferences before registering.
        if let otherCopy {
            shortcutRecovery = .otherCopy(otherCopy)
            return
        }
        guard let registerShortcut else {
            shortcutRecovery = .unavailable
            return
        }
        let logger = Logger(subsystem: "com.lucesumbrarum.SmallDictionary", category: "Shortcut")
        do {
            try registerShortcut(hotKeyBinding)
            registeredAtStartup = hotKeyBinding
            shortcutRecovery = nil
            return
        } catch {
            logger.error("Saved shortcut registration failed: \(String(describing: error))")
        }
        guard hotKeyBinding.normalized != .defaultBinding else {
            shortcutRecovery = .unavailable
            return
        }
        do {
            try registerShortcut(.defaultBinding)
            shortcutRecovery = .usingDefault
        } catch {
            logger.error("Option-Space registration failed: \(String(describing: error))")
            shortcutRecovery = .unavailable
        }
    }

    /// Called after startup registration. Recovery already explains which shortcut works.
    func takeWelcomeShortcut() -> HotKeyBinding? {
        guard registeredAtStartup == hotKeyBinding, !defaults.bool(forKey: SettingsKey.didShowWelcome) else {
            return nil
        }
        defaults.set(true, forKey: SettingsKey.didShowWelcome)
        return hotKeyBinding
    }

    func saveRegisteredShortcut(_ binding: HotKeyBinding) {
        hotKeyBinding = binding
        shortcutRecovery = nil
    }

    // MARK: - Stored state

    var theme: PanelTheme {
        didSet { defaults.set(theme.rawValue, forKey: SettingsKey.theme) }
    }

    var returnAction: ReturnAction {
        didSet { defaults.set(returnAction.rawValue, forKey: SettingsKey.returnAction) }
    }

    var hotKeyBinding: HotKeyBinding {
        didSet {
            guard hotKeyBinding != oldValue else { return }
            persist()
            onHotKeyChange?(hotKeyBinding)
        }
    }

    // MARK: - Hook point
    @ObservationIgnored var registerShortcut: ((HotKeyBinding) throws -> Void)?
    var onHotKeyChange: ((HotKeyBinding) -> Void)?

    // MARK: - Init

    // UserDefaults is injected rather than gated behind a TEST_SUPPORT
    // compilation condition (SmallDictionary's test-support framework target
    // defines none): production passes `.standard`, unit tests pass a fresh
    // throwaway suite so they never read or mutate the live app profile.
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        theme = defaults.string(forKey: SettingsKey.theme)
            .flatMap(PanelTheme.init(rawValue:)) ?? .bookSpine
        returnAction = defaults.string(forKey: SettingsKey.returnAction)
            .flatMap(ReturnAction.init(rawValue:)) ?? .lookUp
        self.hotKeyBinding = Self.load(from: defaults)
    }

    // MARK: - Persistence

    private func persist() {
        defaults.set(Int(hotKeyBinding.keyCode), forKey: SettingsKey.hotKeyCode)
        defaults.set(Int(hotKeyBinding.modifiers), forKey: SettingsKey.hotKeyModifiers)
    }

    private static func load(from defaults: UserDefaults) -> HotKeyBinding {
        // Both keys must be present for a valid saved binding.
        guard defaults.object(forKey: SettingsKey.hotKeyCode) != nil,
              defaults.object(forKey: SettingsKey.hotKeyModifiers) != nil
        else {
            return .defaultBinding
        }
        // truncatingIfNeeded: garbage values from a foreign writer must never trap.
        let keyCode = UInt32(bitPattern: Int32(truncatingIfNeeded: defaults.integer(forKey: SettingsKey.hotKeyCode)))
        let mods    = UInt32(bitPattern: Int32(truncatingIfNeeded: defaults.integer(forKey: SettingsKey.hotKeyModifiers)))
        return HotKeyBinding(keyCode: keyCode, modifiers: mods)
    }
}
