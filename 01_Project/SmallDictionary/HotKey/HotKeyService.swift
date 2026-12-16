import AppKit
import Carbon.HIToolbox

// MARK: - HotKeyError

enum HotKeyError: Error, CustomStringConvertible {
    case invalidModifiers
    case registrationFailed(OSStatus)

    var description: String {
        switch self {
        case .invalidModifiers:
            // HOUSE RULE: UI copy spells out modifier names — no glyph characters.
            return "Hotkey binding must include at least one modifier key "
                 + "(Command, Option, Control, or Shift) together with a regular key. "
                 + "Bare function keys and modifier-only combinations are not valid hotkeys."
        case .registrationFailed(let status):
            return "RegisterEventHotKey failed with OSStatus \(status)."
        }
    }
}

// MARK: - HotKeyService

/// Registers a global Carbon hotkey that fires regardless of which app is focused.
/// Uses `RegisterEventHotKey` — no Accessibility or Input-Monitoring permission required.
///
/// SmallDictionary is NON-sandboxed, so unlike sandboxed apps it CAN register
/// option-only shortcuts on macOS 15+ (LaunchAway, which is sandboxed, had to
/// require Command or Control). Validation therefore only rejects structurally
/// meaningless bindings: no modifier at all, bare function keys, and
/// modifier-key-only combos.
///
/// Usage:
/// ```swift
/// try hotKeyService.register(AppSettings.shared.hotKeyBinding) {
///     panelController.toggle()
/// }
/// ```
///
/// Rebinding (e.g. from Settings):
/// ```swift
/// try hotKeyService.rebind(newBinding) { panelController.toggle() }
/// ```
///
/// Call `unregister()` from `applicationWillTerminate` — do NOT rely on `deinit`
/// (a `@MainActor` class's `deinit` is nonisolated under Swift 6 and cannot touch
/// the non-Sendable Carbon refs).
@MainActor
final class HotKeyService {

    // MARK: - Constants

    /// Unique four-char code for this app's EventHotKeyID.
    /// 'SDct' = 0x53446374 (SmallDictionary).
    private static let kSignature: OSType = 0x53446374

    /// Instance id for this service. The toggle hotkey uses id 1.
    /// A future Esc-dismiss service will use id 2.
    private let instanceID: UInt32

    // MARK: - State

    private var activeBinding: HotKeyBinding?
    private var hotKeyRef: EventHotKeyRef?
    private var handlerRef: EventHandlerRef?
    private var onTrigger: (@MainActor () -> Void)?

    // MARK: - Init

    /// - Parameter instanceID: Stable id for this hotkey slot (1 = toggle, 2 = Esc-dismiss).
    ///   Must be unique across all `HotKeyService` instances in the process.
    init(instanceID: UInt32 = 1) {
        self.instanceID = instanceID
    }

    // MARK: - Validation

    /// Key codes that are themselves modifier keys (Shift, Option, Command,
    /// Control, Function, Caps Lock — left and right variants). A hotkey whose
    /// "key" is a modifier key is a modifier-only combo and meaningless.
    static func isModifierKeyCode(_ keyCode: UInt32) -> Bool {
        switch Int(keyCode) {
        case kVK_Command, kVK_RightCommand,
             kVK_Option, kVK_RightOption,
             kVK_Control, kVK_RightControl,
             kVK_Shift, kVK_RightShift,
             kVK_Function, kVK_CapsLock:
            return true
        default:
            return false
        }
    }

    /// Returns `true` when the binding is safe to pass to `RegisterEventHotKey`.
    ///
    /// Relaxed vs. LaunchAway: SmallDictionary is non-sandboxed, so option-only
    /// bindings (including the Option-Space default) are ACCEPTED. Still rejected:
    /// * no modifier at all (this also covers bare function keys — a hotkey
    ///   that fires on an unmodified key would shadow normal typing);
    /// * a key code that is itself a modifier key (modifier-only combos).
    ///
    /// The binding is normalized first, so stray bits (e.g. `alphaLock`) do not
    /// invalidate an otherwise good binding.
    static func isValid(_ binding: HotKeyBinding) -> Bool {
        let binding = binding.normalized
        guard binding.modifiers != 0 else { return false }
        guard !isModifierKeyCode(binding.keyCode) else { return false }
        return true
    }

    // MARK: - Register

    /// Installs the Carbon event handler (once per instance) and registers `binding`
    /// as a system-wide hotkey. Throws `HotKeyError.invalidModifiers` before touching
    /// Carbon APIs when the binding fails `isValid`.
    ///
    /// Keep the current registration live until Carbon accepts its replacement.
    func register(_ binding: HotKeyBinding, onTrigger: @escaping @MainActor () -> Void) throws {
        guard Self.isValid(binding) else { throw HotKeyError.invalidModifiers }
        let binding = binding.normalized

        if activeBinding == binding {
            self.onTrigger = onTrigger
            return
        }
        try installHandlerIfNeeded()
        var replacement: EventHotKeyRef?
        let status = RegisterEventHotKey(binding.keyCode, binding.modifiers,
            EventHotKeyID(signature: Self.kSignature, id: instanceID),
            GetApplicationEventTarget(), 0, &replacement)
        guard status == noErr, let replacement else {
            if hotKeyRef == nil { unregister() }
            throw HotKeyError.registrationFailed(status)
        }
        if let hotKeyRef {
            let removal = UnregisterEventHotKey(hotKeyRef)
            if removal != noErr {
                UnregisterEventHotKey(replacement)
                throw HotKeyError.registrationFailed(removal)
            }
        }
        hotKeyRef = replacement
        activeBinding = binding
        self.onTrigger = onTrigger
    }

    private func installHandlerIfNeeded() throws {
        guard handlerRef == nil else { return }
        // Install the application-level event handler once.
        // The C closure is a plain function pointer — it cannot capture Swift context.
        // `userData` carries `self` via an unretained Unmanaged pointer.
        var spec = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind:  UInt32(kEventHotKeyPressed)
        )
        let selfPtr = Unmanaged.passUnretained(self).toOpaque()

        let status = InstallEventHandler(
            GetApplicationEventTarget(),
            { (_, event, userData) -> OSStatus in
                guard let event, let userData else { return OSStatus(noErr) }

                // Read which hotkey fired and filter to this instance's id.
                // Every installed handler receives every hotkey event in the process,
                // so filtering is required when multiple HotKeyService instances exist.
                var firedID = EventHotKeyID()
                GetEventParameter(
                    event,
                    EventParamName(kEventParamDirectObject),
                    EventParamType(typeEventHotKeyID),
                    nil,
                    MemoryLayout<EventHotKeyID>.size,
                    nil,
                    &firedID
                )

                // Hop to the main actor before touching @MainActor-isolated state.
                Task { @MainActor in
                    let svc = Unmanaged<HotKeyService>
                        .fromOpaque(userData)
                        .takeUnretainedValue()
                    if firedID.id == svc.instanceID {
                        svc.onTrigger?()
                    }
                }
                return OSStatus(noErr)
            },
            1,          // event type count
            &spec,
            selfPtr,
            &handlerRef
        )

        guard status == noErr else { throw HotKeyError.registrationFailed(status) }
    }

    // MARK: - Unregister

    /// Unregisters the current hotkey and removes the event handler.
    /// Safe to call when not registered (no-op).
    func unregister() {
        activeBinding = nil
        if let hotKeyRef { UnregisterEventHotKey(hotKeyRef); self.hotKeyRef = nil }
        if let handlerRef { RemoveEventHandler(handlerRef); self.handlerRef = nil }
        onTrigger = nil
    }

    // MARK: - Rebind

    /// Replace the binding while retaining the existing one on failure.
    /// Throws the same errors as `register`.
    func rebind(_ binding: HotKeyBinding, onTrigger: @escaping @MainActor () -> Void) throws {
        try register(binding, onTrigger: onTrigger)
    }
}
