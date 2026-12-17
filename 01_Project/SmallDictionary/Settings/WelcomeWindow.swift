import AppKit
import SwiftUI

/// Nonmodal so a first press of the advertised shortcut can go straight to lookup.
@MainActor
final class WelcomeWindow: NSWindow {
    init(binding: HotKeyBinding) {
        super.init(contentRect: .zero, styleMask: [.titled, .closable, .fullSizeContentView],
                   backing: .buffered, defer: false)
        isReleasedWhenClosed = false
        title = "Welcome to \(AppIdentity.name)"
        titleVisibility = .hidden
        titlebarAppearsTransparent = true
        collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
        let shortcut = HotKeyFormatter.modifierString(for: binding.modifiers)
            + HotKeyFormatter.displayKey(binding.keyCode)
        let view = NSHostingView(rootView: WelcomeView(shortcut: shortcut) { [weak self] in
            self?.performClose(nil)
        })
        contentView = view
        setContentSize(view.fittingSize)
        center()
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        let modifiers = event.modifierFlags.intersection([.command, .option, .control, .shift])
        if modifiers == .command && event.charactersIgnoringModifiers?.lowercased() == "w" {
            performClose(nil)
            return true
        }
        return super.performKeyEquivalent(with: event)
    }

    override func cancelOperation(_ sender: Any?) { performClose(nil) }
}

private struct WelcomeView: View {
    let shortcut: String
    let close: () -> Void

    var body: some View {
        VStack(spacing: 16) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .frame(width: 76, height: 76)
                .accessibilityHidden(true)
            Text("Welcome to \(AppIdentity.name)")
                .font(.custom("Baskerville", fixedSize: 32))
                .accessibilityAddTraits(.isHeader)
            Text("Press your shortcut in any app to look up a German or English word.")
            Text(verbatim: shortcut)
                .font(.title3.weight(.semibold))
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .background(.quaternary, in: RoundedRectangle(cornerRadius: 8))
            Text("æsh runs in the background without a Dock or menu bar icon. Press Command-Comma in the lookup panel to open Settings.")
                .foregroundStyle(.secondary)
            AppKitButton(title: "Got It", onClick: close)
                .fixedSize()
        }
        .multilineTextAlignment(.center)
        .frame(width: 320)
        .fixedSize(horizontal: false, vertical: true)
        .padding([.horizontal, .bottom], 32)
        .padding(.top, 12)
    }
}
