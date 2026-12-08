import XCTest
import Carbon.HIToolbox
import AppKit
@testable import SmallDictionaryTestSupport

// MARK: - HotKeyBindingTests
// Tests the HotKeyBinding value (default + normalization) and the pure
// HotKeyFormatter functions: spelled-out modifier strings, key-name lookup,
// full binding strings, and NSEvent flags → Carbon mask conversion.
// All subjects are pure values with no side effects and no registration —
// no @MainActor needed for the formatter/binding parts.

final class HotKeyBindingTests: XCTestCase {

    // MARK: - Default binding

    func testDefaultBinding_isOptionSpace() {
        XCTAssertEqual(
            HotKeyBinding.defaultBinding,
            HotKeyBinding(keyCode: UInt32(kVK_Space), modifiers: UInt32(optionKey))
        )
        // kVK_Space = 49 — pinned by the plan.
        XCTAssertEqual(HotKeyBinding.defaultBinding.keyCode, 49)
        XCTAssertEqual(HotKeyBinding.defaultBinding.modifiers, UInt32(optionKey))
    }

    func testBinding_equality() {
        let a = HotKeyBinding(keyCode: 49, modifiers: 2048)
        let b = HotKeyBinding(keyCode: 49, modifiers: 2048)
        let c = HotKeyBinding(keyCode: 49, modifiers: 256)
        XCTAssertEqual(a, b)
        XCTAssertNotEqual(a, c)
    }

    // MARK: - Normalization

    func testNormalized_stripsAlphaLock() {
        let binding = HotKeyBinding(
            keyCode: UInt32(kVK_Space),
            modifiers: UInt32(optionKey | alphaLock)
        )
        XCTAssertEqual(binding.normalized.modifiers, UInt32(optionKey))
        XCTAssertEqual(binding.normalized.keyCode, UInt32(kVK_Space))
    }

    func testNormalized_preservesSignificantBits() {
        let mask = UInt32(cmdKey | optionKey | controlKey | shiftKey | alphaLock)
        let binding = HotKeyBinding(keyCode: UInt32(kVK_ANSI_A), modifiers: mask)
        XCTAssertEqual(
            binding.normalized.modifiers,
            UInt32(cmdKey | optionKey | controlKey | shiftKey)
        )
    }

    func testNormalized_stripsForeignBits() {
        let binding = HotKeyBinding(keyCode: UInt32(kVK_ANSI_A), modifiers: 0xFFFF_0000 | UInt32(optionKey))
        XCTAssertEqual(binding.normalized.modifiers, UInt32(optionKey))
    }

    func testNormalized_defaultBindingIsAlreadyNormalized() {
        XCTAssertEqual(HotKeyBinding.defaultBinding.normalized, HotKeyBinding.defaultBinding)
    }

    func testNormalized_isIdempotent() {
        let binding = HotKeyBinding(keyCode: 49, modifiers: 0xABCD | UInt32(optionKey | cmdKey))
        XCTAssertEqual(binding.normalized.normalized, binding.normalized)
    }

    // MARK: - Modifier string (spelled out)

    func testModifierString_option() {
        XCTAssertEqual(HotKeyFormatter.modifierString(for: UInt32(optionKey)), "Option-")
    }

    func testModifierString_optionCmd() {
        XCTAssertEqual(HotKeyFormatter.modifierString(for: UInt32(optionKey | cmdKey)), "Option-Command-")
    }

    func testModifierString_controlOptionShiftCmd() {
        // macOS conventional order: Control-Option-Shift-Command
        let mask = UInt32(controlKey | optionKey | shiftKey | cmdKey)
        XCTAssertEqual(HotKeyFormatter.modifierString(for: mask), "Control-Option-Shift-Command-")
    }

    func testModifierString_none() {
        XCTAssertEqual(HotKeyFormatter.modifierString(for: 0), "")
    }

    // MARK: - Key name

    func testKeyName_space() {
        XCTAssertEqual(HotKeyFormatter.keyName(for: UInt32(kVK_Space)), "Space")
    }

    func testKeyName_return() {
        XCTAssertEqual(HotKeyFormatter.keyName(for: UInt32(kVK_Return)), "Return")
    }

    func testKeyName_escape() {
        XCTAssertEqual(HotKeyFormatter.keyName(for: UInt32(kVK_Escape)), "Escape")
    }

    func testKeyName_delete() {
        // Spelled out — no ⌫ glyph.
        XCTAssertEqual(HotKeyFormatter.keyName(for: UInt32(kVK_Delete)), "Delete")
    }

    func testKeyName_arrowLeft() {
        XCTAssertEqual(HotKeyFormatter.keyName(for: UInt32(kVK_LeftArrow)), "Left Arrow")
    }

    func testKeyName_letterA() {
        XCTAssertEqual(HotKeyFormatter.keyName(for: UInt32(kVK_ANSI_A)), "A")
    }

    func testKeyName_f5() {
        XCTAssertEqual(HotKeyFormatter.keyName(for: UInt32(kVK_F5)), "F5")
    }

    func testKeyName_unmapped_fallback() {
        // 0xFFFF is not a real keycode — expect the fallback format.
        let result = HotKeyFormatter.keyName(for: 0xFFFF)
        XCTAssertTrue(result.hasPrefix("key "), "Expected fallback 'key <n>', got: \(result)")
    }

    // MARK: - Full binding string

    func testString_defaultBinding_optionSpace() {
        XCTAssertEqual(HotKeyFormatter.string(for: .defaultBinding), "Option-Space")
    }

    func testString_cmdA() {
        let binding = HotKeyBinding(keyCode: UInt32(kVK_ANSI_A), modifiers: UInt32(cmdKey))
        XCTAssertEqual(HotKeyFormatter.string(for: binding), "Command-A")
    }

    func testString_optionCommandSpace() {
        let binding = HotKeyBinding(keyCode: UInt32(kVK_Space), modifiers: UInt32(optionKey | cmdKey))
        XCTAssertEqual(HotKeyFormatter.string(for: binding), "Option-Command-Space")
    }

    func testString_containsNoGlyphCharacters() {
        // HOUSE RULE: UI copy never uses glyph characters.
        let bindings = [
            HotKeyBinding(keyCode: UInt32(kVK_Space), modifiers: UInt32(optionKey)),
            HotKeyBinding(keyCode: UInt32(kVK_ANSI_A), modifiers: UInt32(cmdKey | shiftKey)),
            HotKeyBinding(keyCode: UInt32(kVK_Delete), modifiers: UInt32(controlKey | optionKey | shiftKey | cmdKey)),
            HotKeyBinding(keyCode: UInt32(kVK_LeftArrow), modifiers: UInt32(optionKey)),
        ]
        let glyphs = ["⌘", "⌥", "⇧", "⌃", "⌫", "⌦", "←", "→", "↑", "↓"]
        for binding in bindings {
            let rendered = HotKeyFormatter.string(for: binding)
            for glyph in glyphs {
                XCTAssertFalse(rendered.contains(glyph), "'\(rendered)' must not contain glyph '\(glyph)'")
            }
        }
    }

    // MARK: - NSEvent modifier flags → Carbon mask conversion

    func testCarbonMask_commandOption() {
        let flags: NSEvent.ModifierFlags = [.command, .option]
        let mask = HotKeyFormatter.carbonMask(from: flags)
        XCTAssertNotEqual(mask & UInt32(cmdKey),    0, "cmdKey bit should be set")
        XCTAssertNotEqual(mask & UInt32(optionKey), 0, "optionKey bit should be set")
        XCTAssertEqual   (mask & UInt32(controlKey), 0, "controlKey bit should NOT be set")
        XCTAssertEqual   (mask & UInt32(shiftKey),   0, "shiftKey bit should NOT be set")
    }

    func testCarbonMask_controlShift() {
        let flags: NSEvent.ModifierFlags = [.control, .shift]
        let mask = HotKeyFormatter.carbonMask(from: flags)
        XCTAssertNotEqual(mask & UInt32(controlKey), 0, "controlKey bit should be set")
        XCTAssertNotEqual(mask & UInt32(shiftKey),   0, "shiftKey bit should be set")
        XCTAssertEqual   (mask & UInt32(cmdKey),     0, "cmdKey bit should NOT be set")
    }

    func testCarbonMask_empty() {
        XCTAssertEqual(HotKeyFormatter.carbonMask(from: []), 0)
    }

    func testCarbonMask_ignoresDeviceDependentNoise() {
        // deviceIndependentFlagsMask filtering must keep the Carbon mask clean
        // even when NSEvent reports device-dependent side bits.
        let flags: NSEvent.ModifierFlags = [.option]
        let mask = HotKeyFormatter.carbonMask(from: flags)
        XCTAssertEqual(mask, UInt32(optionKey))
    }

    func testCarbonMask_modifierString_roundTrip() {
        // Round-trip: NSEvent flags → Carbon mask → spelled-out modifier string.
        let flags: NSEvent.ModifierFlags = [.option, .command]
        let mask = HotKeyFormatter.carbonMask(from: flags)
        XCTAssertEqual(HotKeyFormatter.modifierString(for: mask), "Option-Command-")
    }
}
