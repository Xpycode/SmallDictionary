import AppKit

enum HelpShortcut {
    /// Match the typed character, including layouts where Question Mark is not on Slash.
    static func matches(_ event: NSEvent) -> Bool {
        guard event.type == .keyDown,
              event.modifierFlags.intersection([.command, .shift, .control, .option]) == [.command, .shift]
        else { return false }
        return event.charactersIgnoringModifiers == "?" || event.characters == "?"
    }
}
