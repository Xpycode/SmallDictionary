import AppKit
import XCTest
import Carbon.HIToolbox
@testable import SmallDictionaryTestSupport

// MARK: - AppSettingsTests
// UserDefaults round-trip with an injected throwaway suite — the tests never
// read or mutate the live app profile (SmallDictionary's test-support target
// defines no TEST_SUPPORT compilation condition, so injection replaces
// LaunchAway's AppPreferences split).

@MainActor
final class AppSettingsTests: XCTestCase {

    // MARK: - Fixtures

    /// Unique suite per test instance — a suite is only ever read by the test
    /// that created it, so cross-test interference is impossible.
    private lazy var suiteName: String =
        "com.lucesumbrarum.SmallDictionary.Tests.\(UUID().uuidString)"

    /// Lazy (not setUp) so it stays MainActor-isolated like the rest of the
    /// class — a nonisolated `setUp` override can't touch a @MainActor property
    /// (LaunchAway's test-suite precedent). The throwaway suites accumulate as
    /// plist files in the test host's Preferences dir exactly like LaunchAway's
    /// `AppPreferences` test suites do; they never collide with the live profile.
    private lazy var defaults: UserDefaults = UserDefaults(suiteName: suiteName)!

    func testFirstLaunchUsesRegisteredBindingOnlyOnce() {
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let settings = AppSettings(defaults: defaults)
        let custom = HotKeyBinding(keyCode: UInt32(kVK_ANSI_J), modifiers: UInt32(optionKey | controlKey))
        settings.hotKeyBinding = custom
        XCTAssertNil(settings.takeWelcomeShortcut())
        settings.registerShortcut = { _ in }
        settings.startShortcut()
        XCTAssertEqual(settings.takeWelcomeShortcut(), custom)
        XCTAssertNil(settings.takeWelcomeShortcut())
        let relaunched = AppSettings(defaults: defaults)
        relaunched.registerShortcut = { _ in }
        relaunched.startShortcut()
        XCTAssertNil(relaunched.takeWelcomeShortcut())
    }

    func testRecoveryTakesPriorityOverWelcome() {
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let settings = AppSettings(defaults: defaults)
        settings.startShortcut(otherCopy: .smallDictionary)
        XCTAssertNil(settings.takeWelcomeShortcut())
        settings.startShortcut()
        XCTAssertNil(settings.takeWelcomeShortcut())
        settings.hotKeyBinding = .init(keyCode: UInt32(kVK_ANSI_J), modifiers: UInt32(controlKey))
        settings.registerShortcut = { if $0 != .defaultBinding { throw HotKeyError.invalidModifiers } }
        settings.startShortcut()
        XCTAssertEqual(settings.shortcutRecovery, .usingDefault)
        XCTAssertNil(settings.takeWelcomeShortcut())
        settings.registerShortcut = { _ in }
        settings.startShortcut()
        XCTAssertEqual(settings.takeWelcomeShortcut(), settings.hotKeyBinding)
    }

    func testUpgradeWaitsForPreviousCopyAndRestoresEachPreferencesFormatOnRestart() {
        let saved = HotKeyBinding(keyCode: UInt32(kVK_ANSI_J), modifiers: UInt32(optionKey | shiftKey))
        defaults.set(Int(saved.keyCode), forKey: "hotKeyCode")
        defaults.set(Int(saved.modifiers), forKey: "hotKeyModifiers")
        for preview in [false, true] {
            if preview {
                defaults.set("indigoBookmark", forKey: "panelTheme")
                defaults.set("copy", forKey: "returnAction")
            }
            let waiting = AppSettings(defaults: defaults)
            waiting.registerShortcut = { _ in XCTFail("The previous app still owns the shortcut") }
            waiting.startShortcut(otherCopy: .smallDictionary)
            XCTAssertEqual(waiting.shortcutRecovery, .otherCopy(.smallDictionary))
            let refusal = waiting.applyShortcut(.defaultBinding)
            XCTAssertNotNil(refusal)
            XCTAssertEqual(waiting.shortcutMessage(after: refusal), refusal)
            XCTAssertEqual(waiting.shortcutRecovery, .otherCopy(.smallDictionary))

            var registered: [HotKeyBinding] = []
            let restarted = AppSettings(defaults: defaults)
            restarted.registerShortcut = { registered.append($0) }
            restarted.startShortcut()
            XCTAssertEqual(registered, [saved])
            XCTAssertNil(restarted.shortcutRecovery)
            XCTAssertEqual(restarted.theme, preview ? .indigoBookmark : .bookSpine)
            XCTAssertEqual(restarted.returnAction, preview ? .copy : .lookUp)
        }
    }

    func testSecondAshCopyDoesNotClaimShortcut() {
        let settings = AppSettings(defaults: defaults)
        settings.registerShortcut = { _ in XCTFail("Another copy is running") }
        settings.startShortcut(otherCopy: .ash)
        XCTAssertEqual(settings.shortcutRecovery, .otherCopy(.ash))
        XCTAssertNotNil(settings.applyShortcut(.defaultBinding))
    }

    func testStartupUsesTemporaryFallbackWithoutReplacingSavedChoice() {
        let settings = AppSettings(defaults: defaults)
        let saved = HotKeyBinding(keyCode: UInt32(kVK_ANSI_J), modifiers: UInt32(optionKey | shiftKey))
        settings.hotKeyBinding = saved
        var attempts: [HotKeyBinding] = []
        settings.registerShortcut = { binding in
            attempts.append(binding)
            if binding == saved { throw HotKeyError.registrationFailed(OSStatus(eventHotKeyExistsErr)) }
        }
        settings.startShortcut()
        XCTAssertEqual(attempts, [saved, .defaultBinding])
        XCTAssertEqual(settings.shortcutRecovery, .usingDefault)
        XCTAssertEqual(AppSettings(defaults: defaults).hotKeyBinding, saved)
        let error = settings.applyShortcut(saved)
        XCTAssertNotNil(error)
        XCTAssertTrue(settings.shortcutMessage(after: error)?.contains("Option-Space") == true)
        XCTAssertTrue(settings.shortcutMessage(after: error)?.contains(error ?? "") == true)
        XCTAssertEqual(settings.shortcutRecovery, .usingDefault)
        XCTAssertNil(settings.applyShortcut(.defaultBinding))
        XCTAssertNil(settings.shortcutRecovery)
        XCTAssertNil(settings.shortcutMessage(after: nil))
        XCTAssertEqual(AppSettings(defaults: defaults).hotKeyBinding, .defaultBinding)
    }

    func testStartupWithoutShortcutRecoversAndRelaunchUsesReplacement() {
        let settings = AppSettings(defaults: defaults)
        let saved = HotKeyBinding(keyCode: UInt32(kVK_ANSI_J), modifiers: UInt32(optionKey | shiftKey))
        let replacement = HotKeyBinding(keyCode: UInt32(kVK_ANSI_K), modifiers: UInt32(controlKey | optionKey))
        settings.hotKeyBinding = saved
        var attempts: [HotKeyBinding] = []
        settings.registerShortcut = { binding in
            attempts.append(binding)
            if binding != replacement { throw HotKeyError.registrationFailed(OSStatus(eventHotKeyExistsErr)) }
        }
        settings.startShortcut()
        XCTAssertEqual(attempts, [saved, .defaultBinding])
        XCTAssertEqual(settings.shortcutRecovery, .unavailable)
        XCTAssertNotNil(settings.applyShortcut(saved))
        XCTAssertEqual(settings.shortcutRecovery, .unavailable)
        XCTAssertEqual(AppSettings(defaults: defaults).hotKeyBinding, saved)
        XCTAssertNil(settings.applyShortcut(replacement))
        XCTAssertNil(settings.shortcutRecovery)

        let relaunched = AppSettings(defaults: defaults)
        attempts.removeAll()
        relaunched.registerShortcut = settings.registerShortcut
        relaunched.startShortcut()
        XCTAssertEqual(attempts, [replacement])
        XCTAssertNil(relaunched.shortcutRecovery)
    }

    func testDefaultConflictDoesNotRegisterSameShortcutTwice() {
        let settings = AppSettings(defaults: defaults)
        var attempts: [HotKeyBinding] = []
        settings.registerShortcut = { binding in
            attempts.append(binding)
            throw HotKeyError.registrationFailed(OSStatus(eventHotKeyExistsErr))
        }
        settings.startShortcut()
        XCTAssertEqual(attempts, [.defaultBinding])
        XCTAssertEqual(settings.shortcutRecovery, .unavailable)
    }

    func testReturnActionDefaultsToLookupAndPersistsIndependently() {
        let settings = AppSettings(defaults: defaults)
        XCTAssertEqual(settings.returnAction, .lookUp)
        settings.onHotKeyChange = { _ in XCTFail("Should not register a hotkey") }
        settings.returnAction = .copy
        XCTAssertEqual(AppSettings(defaults: defaults).returnAction, .copy)
        settings.returnAction = .lookUp
        XCTAssertEqual(AppSettings(defaults: defaults).returnAction, .lookUp)
    }

    func testThemeDefaultsAndUnknownValuesUseBookSpine() {
        XCTAssertEqual(AppSettings(defaults: defaults).theme, .bookSpine)
        defaults.set("retired", forKey: "panelTheme")
        XCTAssertEqual(AppSettings(defaults: defaults).theme, .bookSpine)
    }

    func testThemesPersistIndependentlyOfKeyboardSettings() {
        let settings = AppSettings(defaults: defaults)
        settings.returnAction = .copy
        settings.onHotKeyChange = { _ in XCTFail("Theme must not register a shortcut") }
        for theme in PanelTheme.allCases {
            settings.theme = theme
            let restored = AppSettings(defaults: defaults)
            XCTAssertEqual(restored.theme, theme)
            XCTAssertEqual(restored.returnAction, .copy)
            XCTAssertEqual(restored.hotKeyBinding, .defaultBinding)
        }
    }

    // MARK: - Defaults

    func testInit_emptyDefaults_yieldsOptionSpaceDefault() {
        let settings = AppSettings(defaults: defaults)
        XCTAssertEqual(settings.hotKeyBinding, HotKeyBinding.defaultBinding)
        XCTAssertEqual(settings.hotKeyBinding.keyCode, UInt32(kVK_Space))
        XCTAssertEqual(settings.hotKeyBinding.modifiers, UInt32(optionKey))
    }

    func testInit_missingOneKey_fallsBackToDefault() {
        // Both keys must be present for a valid saved binding.
        defaults.set(Int(kVK_ANSI_D), forKey: "hotKeyCode")
        let settings = AppSettings(defaults: defaults)
        XCTAssertEqual(settings.hotKeyBinding, HotKeyBinding.defaultBinding)
    }

    // MARK: - Persistence round-trip

    func testAssignment_persistsKeysAsInt() {
        let settings = AppSettings(defaults: defaults)
        settings.hotKeyBinding = HotKeyBinding(
            keyCode: UInt32(kVK_ANSI_A),
            modifiers: UInt32(cmdKey)
        )

        XCTAssertEqual(defaults.object(forKey: "hotKeyCode") as? Int, Int(kVK_ANSI_A))
        XCTAssertEqual(defaults.object(forKey: "hotKeyModifiers") as? Int, Int(cmdKey))
    }

    func testRoundTrip_newInstanceReadsSavedBinding() {
        let saved = HotKeyBinding(
            keyCode: UInt32(kVK_ANSI_J),
            modifiers: UInt32(optionKey | shiftKey)
        )

        AppSettings(defaults: defaults).hotKeyBinding = saved

        let reloaded = AppSettings(defaults: defaults)
        XCTAssertEqual(reloaded.hotKeyBinding, saved)
    }

    func testRoundTrip_defaultBinding() {
        AppSettings(defaults: defaults).hotKeyBinding = .defaultBinding
        let reloaded = AppSettings(defaults: defaults)
        XCTAssertEqual(reloaded.hotKeyBinding, .defaultBinding)
    }

    func testRoundTrip_survivesNegativeModifiersEncoding() {
        // A legacy writer (or LaunchAway-style NSNumber bridging of a full
        // UInt32) may have stored a negative Int — the bitPattern load must
        // recover the original mask.
        defaults.set(Int(kVK_Space), forKey: "hotKeyCode")
        defaults.set(-2033188863, forKey: "hotKeyModifiers")  // Int32 bitPattern of 0x86D0_0001
        let reloaded = AppSettings(defaults: defaults)
        XCTAssertEqual(
            reloaded.hotKeyBinding,
            HotKeyBinding(keyCode: UInt32(kVK_Space), modifiers: 0x86D0_0001)
        )
    }

    // MARK: - Change notification

    func testOnHotKeyChange_firesOnActualChange() {
        let settings = AppSettings(defaults: defaults)
        var received: [HotKeyBinding] = []
        settings.onHotKeyChange = { received.append($0) }

        settings.hotKeyBinding = HotKeyBinding(
            keyCode: UInt32(kVK_ANSI_K),
            modifiers: UInt32(controlKey)
        )
        XCTAssertEqual(received.count, 1)
        XCTAssertEqual(received.first?.keyCode, UInt32(kVK_ANSI_K))
    }

    func testOnHotKeyChange_doesNotFireForSameValue() {
        let settings = AppSettings(defaults: defaults)
        var fireCount = 0
        settings.onHotKeyChange = { _ in fireCount += 1 }

        settings.hotKeyBinding = settings.hotKeyBinding  // same binding
        XCTAssertEqual(fireCount, 0)
    }

    func testOnHotKeyChange_nilByDefault() {
        let settings = AppSettings(defaults: defaults)
        XCTAssertNil(settings.onHotKeyChange)
        // Assigning the same value with no observer must not crash either.
        settings.hotKeyBinding = .defaultBinding
    }

    func testRegistrationAndResetOnlyPersistOnSuccess() {
        let settings = AppSettings(defaults: defaults)
        let custom = HotKeyBinding(keyCode: UInt32(kVK_ANSI_K), modifiers: UInt32(controlKey | optionKey))
        var attempts: [HotKeyBinding] = []
        settings.registerShortcut = { attempts.append($0) }
        XCTAssertNil(settings.applyShortcut(custom))
        XCTAssertEqual(AppSettings(defaults: defaults).hotKeyBinding, custom)
        settings.registerShortcut = { _ in throw HotKeyError.registrationFailed(OSStatus(eventHotKeyExistsErr)) }
        XCTAssertNotNil(settings.applyShortcut(.defaultBinding))
        XCTAssertEqual(settings.hotKeyBinding, custom)
        XCTAssertEqual(AppSettings(defaults: defaults).hotKeyBinding, custom)
        settings.registerShortcut = { attempts.append($0) }
        XCTAssertNil(settings.applyShortcut(.defaultBinding))
        XCTAssertEqual(attempts, [custom, .defaultBinding])
        XCTAssertEqual(AppSettings(defaults: defaults).hotKeyBinding, .defaultBinding)
    }

    func testReservedAndBareKeysCannotReplaceShortcut() {
        let settings = AppSettings(defaults: defaults)
        settings.registerShortcut = { _ in XCTFail("Should reject before registration") }
        for mask in [0, cmdKey, optionKey | cmdKey] {
            XCTAssertNotNil(settings.applyShortcut(.init(keyCode: UInt32(kVK_Space), modifiers: UInt32(mask))))
        }
        XCTAssertEqual(settings.hotKeyBinding, .defaultBinding)
    }

    func testRecorderActivationAndCancellation() throws {
        let field = ShortcutRecorderField(frame: .zero)
        var captured: [HotKeyBinding] = []
        field.commit = { captured.append($0) }
        func press(_ key: Int, _ flags: NSEvent.ModifierFlags = []) throws {
            let event = try XCTUnwrap(NSEvent.keyEvent(with: .keyDown, location: .zero,
                modifierFlags: flags, timestamp: 0, windowNumber: 0, context: nil,
                characters: "", charactersIgnoringModifiers: "", isARepeat: false, keyCode: UInt16(key)))
            field.keyDown(with: event)
        }
        try press(kVK_Space)
        XCTAssertTrue(field.isRecording)
        try press(kVK_Escape)
        XCTAssertFalse(field.isRecording)
        XCTAssertTrue(field.accessibilityPerformPress())
        _ = field.resignFirstResponder()
        XCTAssertFalse(field.isRecording)
        XCTAssertTrue(captured.isEmpty)
        try press(kVK_Return)
        try press(kVK_ANSI_K, [.control, .option])
        XCTAssertEqual(captured, [.init(keyCode: UInt32(kVK_ANSI_K), modifiers: UInt32(controlKey | optionKey))])
        XCTAssertFalse(field.isRecording)
    }
}
