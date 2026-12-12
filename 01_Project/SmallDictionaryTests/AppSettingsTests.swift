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

    func testReturnActionDefaultsToLookupAndPersistsIndependently() {
        let settings = AppSettings(defaults: defaults)
        XCTAssertEqual(settings.returnAction, .lookUp)
        settings.onHotKeyChange = { _ in XCTFail("Should not register a hotkey") }
        settings.returnAction = .copy
        XCTAssertEqual(AppSettings(defaults: defaults).returnAction, .copy)
        settings.returnAction = .lookUp
        XCTAssertEqual(AppSettings(defaults: defaults).returnAction, .lookUp)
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
}
