import XCTest
import Carbon.HIToolbox
@testable import SmallDictionaryTestSupport

// MARK: - HotKeyServiceTests
// Tests validation logic and error mapping ONLY.
//
// IMPORTANT: these tests must never register a REAL global hotkey — the test
// process would seize the user's Option-Space system-wide while the suite runs.
// `register` is therefore only exercised on the pre-Carbon error path (invalid
// binding throws before any Carbon API is touched). Actual registration is
// verified manually at wave 4.

@MainActor
final class HotKeyServiceTests: XCTestCase {

    // MARK: - Validation: accepted bindings

    func testIsValid_defaultOptionSpaceBinding() {
        // The Option-Space default is valid: SmallDictionary is non-sandboxed,
        // so option-only shortcuts register fine on macOS 15+.
        XCTAssertTrue(HotKeyService.isValid(HotKeyBinding.defaultBinding))
    }

    func testIsValid_optionOnly() {
        let binding = HotKeyBinding(keyCode: UInt32(kVK_ANSI_A), modifiers: UInt32(optionKey))
        XCTAssertTrue(HotKeyService.isValid(binding))
    }

    func testIsValid_commandOnly() {
        let binding = HotKeyBinding(keyCode: UInt32(kVK_ANSI_A), modifiers: UInt32(cmdKey))
        XCTAssertTrue(HotKeyService.isValid(binding))
    }

    func testIsValid_controlOnly() {
        let binding = HotKeyBinding(keyCode: UInt32(kVK_ANSI_A), modifiers: UInt32(controlKey))
        XCTAssertTrue(HotKeyService.isValid(binding))
    }

    func testIsValid_shiftPlusOption() {
        let binding = HotKeyBinding(
            keyCode: UInt32(kVK_ANSI_S),
            modifiers: UInt32(shiftKey | optionKey)
        )
        XCTAssertTrue(HotKeyService.isValid(binding))
    }

    func testIsValid_functionKeyWithModifier() {
        // F-keys WITH a modifier are fine — only *bare* function keys are rejected.
        let binding = HotKeyBinding(keyCode: UInt32(kVK_F5), modifiers: UInt32(cmdKey))
        XCTAssertTrue(HotKeyService.isValid(binding))
    }

    // MARK: - Validation: rejected bindings

    func testInvalid_noModifiers() {
        // A hotkey with no modifier at all would shadow normal typing.
        let binding = HotKeyBinding(keyCode: UInt32(kVK_ANSI_A), modifiers: 0)
        XCTAssertFalse(HotKeyService.isValid(binding))
    }

    func testInvalid_bareSpace() {
        let binding = HotKeyBinding(keyCode: UInt32(kVK_Space), modifiers: 0)
        XCTAssertFalse(HotKeyService.isValid(binding))
    }

    func testInvalid_bareFunctionKey() {
        // Bare function keys (no modifier) are explicitly rejected.
        let binding = HotKeyBinding(keyCode: UInt32(kVK_F5), modifiers: 0)
        XCTAssertFalse(HotKeyService.isValid(binding))
    }

    func testInvalid_modifierKeyCodeAsKey() {
        // A "key" that is itself a modifier key is a modifier-only combo.
        let binding = HotKeyBinding(keyCode: UInt32(kVK_Shift), modifiers: UInt32(optionKey | cmdKey))
        XCTAssertFalse(HotKeyService.isValid(binding))
    }

    func testInvalid_modifierOnlyCombo() {
        let binding = HotKeyBinding(keyCode: UInt32(kVK_Option), modifiers: UInt32(cmdKey))
        XCTAssertFalse(HotKeyService.isValid(binding))
    }

    func testInvalid_capsLockAlone() {
        // alphaLock normalizes away to nothing → no significant modifier left.
        let binding = HotKeyBinding(keyCode: UInt32(kVK_ANSI_A), modifiers: UInt32(alphaLock))
        XCTAssertFalse(HotKeyService.isValid(binding))
    }

    // MARK: - Validation normalizes before judging

    func testIsValid_stripsAlphaLock() {
        // Recorded with Caps Lock on: still valid, and the alphaLock bit is ignored.
        let binding = HotKeyBinding(
            keyCode: UInt32(kVK_Space),
            modifiers: UInt32(optionKey | alphaLock)
        )
        XCTAssertTrue(HotKeyService.isValid(binding))
        XCTAssertEqual(binding.normalized.modifiers, UInt32(optionKey))
    }

    func testIsValid_stripsForeignHighBits() {
        // Junk bits outside the significant mask must not rescue an invalid
        // binding (they normalize to zero modifiers).
        let binding = HotKeyBinding(keyCode: UInt32(kVK_ANSI_A), modifiers: 0xFF00_0000)
        XCTAssertFalse(HotKeyService.isValid(binding))
    }

    // MARK: - Modifier key-code table

    func testIsModifierKeyCode_table() {
        XCTAssertTrue(HotKeyService.isModifierKeyCode(UInt32(kVK_Command)))
        XCTAssertTrue(HotKeyService.isModifierKeyCode(UInt32(kVK_RightCommand)))
        XCTAssertTrue(HotKeyService.isModifierKeyCode(UInt32(kVK_Option)))
        XCTAssertTrue(HotKeyService.isModifierKeyCode(UInt32(kVK_RightOption)))
        XCTAssertTrue(HotKeyService.isModifierKeyCode(UInt32(kVK_Control)))
        XCTAssertTrue(HotKeyService.isModifierKeyCode(UInt32(kVK_RightControl)))
        XCTAssertTrue(HotKeyService.isModifierKeyCode(UInt32(kVK_Shift)))
        XCTAssertTrue(HotKeyService.isModifierKeyCode(UInt32(kVK_RightShift)))
        XCTAssertTrue(HotKeyService.isModifierKeyCode(UInt32(kVK_Function)))
        XCTAssertTrue(HotKeyService.isModifierKeyCode(UInt32(kVK_CapsLock)))

        XCTAssertFalse(HotKeyService.isModifierKeyCode(UInt32(kVK_Space)))
        XCTAssertFalse(HotKeyService.isModifierKeyCode(UInt32(kVK_ANSI_A)))
        XCTAssertFalse(HotKeyService.isModifierKeyCode(UInt32(kVK_F5)))
    }

    // MARK: - Error mapping

    func testRegister_invalidBinding_throwsInvalidModifiersWithoutTouchingCarbon() {
        let service = HotKeyService()
        let invalid = HotKeyBinding(keyCode: UInt32(kVK_ANSI_A), modifiers: 0)
        XCTAssertThrowsError(try service.register(invalid, onTrigger: {})) { error in
            guard case HotKeyError.invalidModifiers = error else {
                return XCTFail("Expected HotKeyError.invalidModifiers, got \(error)")
            }
        }
    }

    func testRegister_modifierOnlyCombo_throwsInvalidModifiers() {
        let service = HotKeyService()
        let invalid = HotKeyBinding(keyCode: UInt32(kVK_Shift), modifiers: UInt32(optionKey))
        XCTAssertThrowsError(try service.register(invalid, onTrigger: {})) { error in
            guard case HotKeyError.invalidModifiers = error else {
                return XCTFail("Expected HotKeyError.invalidModifiers, got \(error)")
            }
        }
    }

    func testUnregister_isSafeWhenNotRegistered() {
        // Must be a no-op, not a crash — AppDelegate calls this unconditionally.
        let service = HotKeyService()
        service.unregister()
    }

    // MARK: - Error descriptions (house rule: spelled out, no glyphs)

    func testErrorDescription_invalidModifiers_spellsOutModifiers() {
        let description = String(describing: HotKeyError.invalidModifiers)
        XCTAssertTrue(description.contains("Command"), "description should spell out 'Command': \(description)")
        XCTAssertTrue(description.contains("Option"), "description should spell out 'Option': \(description)")
        XCTAssertTrue(description.contains("Control"), "description should spell out 'Control': \(description)")
        XCTAssertTrue(description.contains("Shift"), "description should spell out 'Shift': \(description)")
        XCTAssertFalse(description.contains("⌘"))
        XCTAssertFalse(description.contains("⌥"))
        XCTAssertFalse(description.contains("⇧"))
        XCTAssertFalse(description.contains("⌃"))
    }

    func testErrorDescription_registrationFailed_containsStatus() {
        let description = String(describing: HotKeyError.registrationFailed(-9878))
        XCTAssertTrue(description.contains("-9878"), "description should name the OSStatus: \(description)")
    }
}
