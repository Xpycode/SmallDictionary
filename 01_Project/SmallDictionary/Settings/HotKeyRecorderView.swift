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

extension AppSettings {
    func shortcutMessage(after error: String?) -> String? {
        guard let status = shortcutRecovery?.message else { return error }
        guard let error, error != status else { return status }
        return "\(error) \(status)"
    }

    /// Recording and reset must both succeed at registration before saving.
    func applyShortcut(_ proposed: HotKeyBinding) -> String? {
        if case .otherCopy = shortcutRecovery { return shortcutRecovery?.message }
        let binding = proposed.normalized
        guard HotKeyService.isValid(binding) else {
            return "Include Command, Option, Control or Shift with a regular key."
        }
        let name = HotKeyFormatter.displayKey(binding.keyCode)
        if binding.modifiers == UInt32(cmdKey), [",", "W", "Q", "Space"].contains(name) {
            return "This shortcut is reserved. Choose another combination."
        }
        if (binding.modifiers == UInt32(cmdKey | controlKey) && name == "D") ||
            (binding.modifiers == UInt32(cmdKey | optionKey) && name == "Space") {
            return "This shortcut is reserved for Dictionary or LaunchAway."
        }
        guard let registerShortcut else { return "Shortcut registration is unavailable." }
        do {
            try registerShortcut(binding)
            saveRegisteredShortcut(binding)
            return nil
        } catch HotKeyError.registrationFailed(let status) {
            if status == eventHotKeyExistsErr { return "Another app already uses this shortcut." }
            return "Couldn’t register the shortcut (error \(status))."
        } catch {
            return "Couldn’t register the shortcut. \(error.localizedDescription)"
        }
    }
}

extension HotKeyFormatter {
    @MainActor static func displayKey(_ code: UInt32) -> String {
        let fallback = keyName(for: code)
        guard code <= UInt32(kVK_ANSI_Grave), code != UInt32(kVK_Space), code != UInt32(kVK_Return), code != UInt32(kVK_Tab),
              let source = TISCopyCurrentASCIICapableKeyboardLayoutInputSource()?.takeRetainedValue(),
              let raw = TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData)
        else { return fallback }
        let data = Unmanaged<CFData>.fromOpaque(raw).takeUnretainedValue()
        guard let bytes = CFDataGetBytePtr(data) else { return fallback }
        return withExtendedLifetime(source) {
            var dead: UInt32 = 0
            var length = 0
            var buffer = [UniChar](repeating: 0, count: 8)
            let status = UCKeyTranslate(UnsafeRawPointer(bytes).assumingMemoryBound(to: UCKeyboardLayout.self),
                UInt16(code), UInt16(kUCKeyActionDisplay), 0, UInt32(LMGetKbdType()),
                OptionBits(kUCKeyTranslateNoDeadKeysMask), &dead, buffer.count, &length, &buffer)
            guard status == noErr, length > 0 else { return fallback }
            let key = String(utf16CodeUnits: buffer, count: length)
            return key.uppercased()
        }
    }
}

struct HotKeyRecorderView: View {
    @State private var message: String?
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 10) {
                RecorderField(binding: AppSettings.shared.hotKeyBinding,
                    onStart: { message = nil },
                    onHelpShortcut: { message = "This shortcut opens Help. Choose another combination." },
                    commit: apply)
                    .frame(maxWidth: .infinity)
                    .frame(height: 26)
                AppKitButton(title: "Reset to Default") { apply(.defaultBinding) }
                    .fixedSize()
            }
            if let message = AppSettings.shared.shortcutMessage(after: message) {
                Text(message).font(.caption).foregroundStyle(.red)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func apply(_ binding: HotKeyBinding) {
        message = AppSettings.shared.applyShortcut(binding)
    }
}

private struct RecorderField: NSViewRepresentable {
    let binding: HotKeyBinding
    let onStart: () -> Void
    let onHelpShortcut: () -> Void
    let commit: (HotKeyBinding) -> Void

    func makeNSView(context: Context) -> ShortcutRecorderField {
        ShortcutRecorderField(frame: .zero)
    }

    func updateNSView(_ field: ShortcutRecorderField, context: Context) {
        field.binding = binding
        field.onStart = onStart
        field.onHelpShortcut = onHelpShortcut
        field.commit = commit
    }
}

final class ShortcutRecorderField: NSView {
    var binding = HotKeyBinding.defaultBinding { didSet { refresh() } }
    var onStart: (() -> Void)?
    var onHelpShortcut: (() -> Void)?
    var commit: ((HotKeyBinding) -> Void)?
    private(set) var isRecording = false
    private let label = NSTextField(labelWithString: "")

    override init(frame: NSRect) {
        super.init(frame: frame)
        focusRingType = .exterior
        wantsLayer = true
        layer?.cornerRadius = 6
        layer?.borderWidth = 1
        label.alignment = .center
        label.font = .systemFont(ofSize: 13)
        label.translatesAutoresizingMaskIntoConstraints = false
        addSubview(label)
        NSLayoutConstraint.activate([
            label.centerYAnchor.constraint(equalTo: centerYAnchor),
            label.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 6),
            label.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -6)
        ])
        label.lineBreakMode = .byTruncatingMiddle
        label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        setAccessibilityElement(true)
        setAccessibilityRole(.button)
        setAccessibilityLabel("Lookup shortcut")
        DistributedNotificationCenter.default().addObserver(self, selector: #selector(refresh),
            name: Notification.Name(kTISNotifySelectedKeyboardInputSourceChanged as String), object: nil)
        refresh()
    }

    required init?(coder: NSCoder) { fatalError("Unsupported") }

    override var acceptsFirstResponder: Bool { true }
    override var canBecomeKeyView: Bool { true }
    override var wantsUpdateLayer: Bool { true }
    override func updateLayer() {
        layer?.backgroundColor = NSColor.controlBackgroundColor.cgColor
        layer?.borderColor = (isRecording ? NSColor.controlAccentColor : NSColor.separatorColor).cgColor
    }
    override func viewDidChangeEffectiveAppearance() { needsDisplay = true }
    override func hitTest(_ point: NSPoint) -> NSView? { super.hitTest(point) == nil ? nil : self }
    override func mouseDown(with event: NSEvent) {
        if isRecording { cancelRecording() } else { startRecording() }
    }
    override func accessibilityPerformPress() -> Bool {
        startRecording()
        return isRecording
    }
    override func becomeFirstResponder() -> Bool {
        needsDisplay = true
        return super.becomeFirstResponder()
    }
    override func resignFirstResponder() -> Bool {
        cancelRecording()
        return super.resignFirstResponder()
    }
    override var focusRingMaskBounds: NSRect { bounds }
    override func drawFocusRingMask() {
        NSBezierPath(roundedRect: bounds, xRadius: 6, yRadius: 6).fill()
    }
    private func startRecording() {
        guard window?.makeFirstResponder(self) != false else { return }
        isRecording = true
        onStart?()
        refresh()
    }
    func cancelRecording() {
        isRecording = false
        refresh()
    }
    override func keyDown(with event: NSEvent) {
        let key = Int(event.keyCode)
        let mask = HotKeyFormatter.carbonMask(from: event.modifierFlags)
        guard isRecording else {
            if mask == 0, !event.isARepeat, key == kVK_Space || key == kVK_Return {
                startRecording()
            } else {
                super.keyDown(with: event)
            }
            return
        }
        guard !event.isARepeat else { return }
        cancelRecording()
        if key == kVK_Escape { return }
        if HelpShortcut.matches(event) {
            onHelpShortcut?()
            return
        }
        if key == kVK_Tab && (mask == 0 || mask == UInt32(shiftKey)) {
            super.keyDown(with: event)
            return
        }
        commit?(HotKeyBinding(keyCode: UInt32(key), modifiers: mask))
    }

    @objc private func refresh() {
        label.stringValue = isRecording ? "Type shortcut…" :
            HotKeyFormatter.modifierString(for: binding.modifiers) + HotKeyFormatter.displayKey(binding.keyCode)
        label.textColor = isRecording ? .secondaryLabelColor : .labelColor
        setAccessibilityValue(label.stringValue)
        needsDisplay = true
    }
}
