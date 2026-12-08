import SwiftUI
import AppKit
import Carbon.HIToolbox

// MARK: - HotKeyFormatter
// Pure value: converts a HotKeyBinding (Carbon keyCode + modifier mask) to a
// human-readable string like "Option-Space" or "Option-Command-Space".
// HOUSE RULE: app UI copy spells out modifier names — no glyph characters
// (⌘⌥⇧⌃). No side effects; safe to call from tests.

struct HotKeyFormatter {

    // MARK: Modifier names (spelled out; order matches the macOS
    // Control-Option-Shift-Command convention)

    static func modifierString(for carbonMask: UInt32) -> String {
        var parts: [String] = []
        if carbonMask & UInt32(controlKey) != 0 { parts.append("Control") }
        if carbonMask & UInt32(optionKey)  != 0 { parts.append("Option") }
        if carbonMask & UInt32(shiftKey)   != 0 { parts.append("Shift") }
        if carbonMask & UInt32(cmdKey)     != 0 { parts.append("Command") }
        guard !parts.isEmpty else { return "" }
        return parts.joined(separator: "-") + "-"
    }

    // MARK: Key name table (HIToolbox virtual key codes → display strings)
    // Covers Space, Return, common letters/digits, arrows, F-keys. Falls back to
    // "key \(keyCode)" for any unmapped code so the UI always shows something.

    static func keyName(for keyCode: UInt32) -> String {
        switch Int(keyCode) {
        // Special keys (spelled out per the house rule — no ⌫/⌦/arrow glyphs)
        case kVK_Space:             return "Space"
        case kVK_Return:            return "Return"
        case kVK_Tab:               return "Tab"
        case kVK_Escape:            return "Escape"
        case kVK_Delete:            return "Delete"
        case kVK_ForwardDelete:     return "Forward Delete"
        case kVK_Home:              return "Home"
        case kVK_End:               return "End"
        case kVK_PageUp:            return "Page Up"
        case kVK_PageDown:          return "Page Down"
        // Arrows
        case kVK_LeftArrow:         return "Left Arrow"
        case kVK_RightArrow:        return "Right Arrow"
        case kVK_UpArrow:           return "Up Arrow"
        case kVK_DownArrow:         return "Down Arrow"
        // Letters (ANSI — physical key positions, not Unicode chars)
        case kVK_ANSI_A:            return "A"
        case kVK_ANSI_B:            return "B"
        case kVK_ANSI_C:            return "C"
        case kVK_ANSI_D:            return "D"
        case kVK_ANSI_E:            return "E"
        case kVK_ANSI_F:            return "F"
        case kVK_ANSI_G:            return "G"
        case kVK_ANSI_H:            return "H"
        case kVK_ANSI_I:            return "I"
        case kVK_ANSI_J:            return "J"
        case kVK_ANSI_K:            return "K"
        case kVK_ANSI_L:            return "L"
        case kVK_ANSI_M:            return "M"
        case kVK_ANSI_N:            return "N"
        case kVK_ANSI_O:            return "O"
        case kVK_ANSI_P:            return "P"
        case kVK_ANSI_Q:            return "Q"
        case kVK_ANSI_R:            return "R"
        case kVK_ANSI_S:            return "S"
        case kVK_ANSI_T:            return "T"
        case kVK_ANSI_U:            return "U"
        case kVK_ANSI_V:            return "V"
        case kVK_ANSI_W:            return "W"
        case kVK_ANSI_X:            return "X"
        case kVK_ANSI_Y:            return "Y"
        case kVK_ANSI_Z:            return "Z"
        // Digits
        case kVK_ANSI_0:            return "0"
        case kVK_ANSI_1:            return "1"
        case kVK_ANSI_2:            return "2"
        case kVK_ANSI_3:            return "3"
        case kVK_ANSI_4:            return "4"
        case kVK_ANSI_5:            return "5"
        case kVK_ANSI_6:            return "6"
        case kVK_ANSI_7:            return "7"
        case kVK_ANSI_8:            return "8"
        case kVK_ANSI_9:            return "9"
        // Function keys
        case kVK_F1:                return "F1"
        case kVK_F2:                return "F2"
        case kVK_F3:                return "F3"
        case kVK_F4:                return "F4"
        case kVK_F5:                return "F5"
        case kVK_F6:                return "F6"
        case kVK_F7:                return "F7"
        case kVK_F8:                return "F8"
        case kVK_F9:                return "F9"
        case kVK_F10:               return "F10"
        case kVK_F11:               return "F11"
        case kVK_F12:               return "F12"
        case kVK_F13:               return "F13"
        case kVK_F14:               return "F14"
        case kVK_F15:               return "F15"
        case kVK_F16:               return "F16"
        case kVK_F17:               return "F17"
        case kVK_F18:               return "F18"
        case kVK_F19:               return "F19"
        case kVK_F20:               return "F20"
        // Punctuation / symbols (common hotkey targets)
        case kVK_ANSI_Minus:        return "-"
        case kVK_ANSI_Equal:        return "="
        case kVK_ANSI_LeftBracket:  return "["
        case kVK_ANSI_RightBracket: return "]"
        case kVK_ANSI_Backslash:    return "\\"
        case kVK_ANSI_Semicolon:    return ";"
        case kVK_ANSI_Quote:        return "'"
        case kVK_ANSI_Comma:        return ","
        case kVK_ANSI_Period:       return "."
        case kVK_ANSI_Slash:        return "/"
        case kVK_ANSI_Grave:        return "`"
        default:                    return "key \(keyCode)"
        }
    }

    // MARK: Full binding string

    static func string(for binding: HotKeyBinding) -> String {
        modifierString(for: binding.modifiers) + keyName(for: binding.keyCode)
    }

    // MARK: NSEvent modifier flags → Carbon mask

    static func carbonMask(from flags: NSEvent.ModifierFlags) -> UInt32 {
        let device = flags.intersection(.deviceIndependentFlagsMask)
        var mask: UInt32 = 0
        if device.contains(.command) { mask |= UInt32(cmdKey) }
        if device.contains(.option)  { mask |= UInt32(optionKey) }
        if device.contains(.control) { mask |= UInt32(controlKey) }
        if device.contains(.shift)   { mask |= UInt32(shiftKey) }
        return mask
    }
}

// MARK: - RecorderState

private enum RecorderState: Equatable {
    case idle
    case recording
    case error(String)
}

// MARK: - HotKeyRecorderView
// Captures a key combo from the user and writes a validated HotKeyBinding to
// AppSettings.shared.hotKeyBinding. Uses a local NSEvent monitor (fires only
// while the Settings window is key — appropriate for a Settings-window recorder).
// The interactive control is AppKit-backed (NSButton via NSViewRepresentable).

struct HotKeyRecorderView: View {
    @State private var state: RecorderState = .idle
    @State private var monitor: Any?

    private var settings: AppSettings { AppSettings.shared }

    private var isRecording: Bool {
        if case .recording = state { return true }
        return false
    }

    // The whole control is the recorder: click to arm capture, click again (or
    // Escape) to cancel. Idiomatic macOS shortcut recorder.
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HotKeyRecordButton(
                title: buttonTitle,
                isRecording: isRecording,
                onClick: { toggle() }
            )
            .frame(width: 240)

            if case .error(let message) = state {
                Text(message)
                    .font(.caption)
                    .foregroundStyle(.red)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(width: 240, alignment: .leading)
            }
        }
        .onDisappear { removeMonitor() }
    }

    // MARK: - Button title

    private var buttonTitle: String {
        switch state {
        case .idle:
            return HotKeyFormatter.string(for: settings.hotKeyBinding)
        case .recording:
            return "Type a shortcut…"
        case .error:
            return "Invalid shortcut"
        }
    }

    // MARK: - Recording lifecycle

    private func toggle() {
        if isRecording { stopRecording() } else { startRecording() }
    }

    private func startRecording() {
        state = .recording
        installMonitor()
    }

    private func stopRecording() {
        removeMonitor()
        // Return to idle showing whatever is currently saved.
        state = .idle
    }

    private func installMonitor() {
        guard monitor == nil else { return }
        // NSEvent local monitors for .keyDown fire on the main thread.
        // The @MainActor annotation makes Swift 6 strict-concurrency-safe: all
        // state mutations happen on the main actor without extra hops.
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown]) { @MainActor [self] event in
            handleKeyDown(event: event)
        }
    }

    private func removeMonitor() {
        if let m = monitor {
            NSEvent.removeMonitor(m)
            monitor = nil
        }
    }

    // MARK: - Key-down handler

    // Returns nil (swallows the event) when a valid combo is accepted so it does
    // not propagate to other responders. Returns the event unchanged on Escape so
    // the window-level Cancel behaviour fires normally.
    @MainActor
    private func handleKeyDown(event: NSEvent) -> NSEvent? {
        // Escape cancels recording without saving.
        if event.keyCode == UInt16(kVK_Escape) {
            stopRecording()
            return event  // allow Escape to propagate (e.g. dismiss panel)
        }

        let keyCode = UInt32(event.keyCode)

        // A modifier key pressed on its own does not complete a shortcut —
        // swallow it and keep waiting for the real key.
        if HotKeyService.isModifierKeyCode(keyCode) {
            return nil
        }

        let carbonMod = HotKeyFormatter.carbonMask(from: event.modifierFlags)
        let candidate = HotKeyBinding(keyCode: keyCode, modifiers: carbonMod)

        if HotKeyService.isValid(candidate) {
            settings.hotKeyBinding = candidate.normalized
            stopRecording()
            return nil  // swallow — combo must not leak to the app
        } else if carbonMod == 0 {
            // House rule: spell out modifier names in UI copy, never glyphs.
            state = .error("Add at least one modifier key (Command, Option, Control, or Shift).")
            removeMonitor()
            return nil
        } else {
            state = .error("Combine the modifier with a regular key (not another modifier key).")
            removeMonitor()
            return nil
        }
    }
}

// MARK: - HotKeyRecordButton
// AppKit-backed click-to-record control (house rule: interactive controls are
// AppKit views, here NSButton wrapped in NSViewRepresentable).

private struct HotKeyRecordButton: NSViewRepresentable {
    let title: String
    let isRecording: Bool
    let onClick: () -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeNSView(context: Context) -> NSButton {
        let button = NSButton(
            title: title,
            target: context.coordinator,
            action: #selector(Coordinator.clicked(_:))
        )
        button.bezelStyle = .rounded
        button.font = .monospacedSystemFont(ofSize: 13, weight: .medium)
        button.setContentHuggingPriority(.required, for: .horizontal)
        context.coordinator.onClick = onClick
        return button
    }

    func updateNSView(_ button: NSButton, context: Context) {
        context.coordinator.onClick = onClick
        if button.title != title {
            button.title = title
        }
        // While recording, show the keyboard-focus ring to signal capture mode.
        button.focusRingType = isRecording ? .exterior : .none
    }

    // @MainActor: AppKit delivers target-action messages on the main thread,
    // so the coordinator can hold MainActor state without an isolation hop.
    @MainActor
    final class Coordinator: NSObject {
        var onClick: (() -> Void)?

        @objc func clicked(_ sender: NSButton) {
            onClick?()
        }
    }
}

// MARK: - Preview

#Preview {
    HotKeyRecorderView()
        .padding(24)
}
