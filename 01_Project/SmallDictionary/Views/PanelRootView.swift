import SwiftUI

/// Content of the lookup panel: search field + settings gear on top, results
/// list or empty-state below. Escape dismisses via `.onKeyPress` (LaunchAway
/// pattern), handled at this level so no child view needs to intercept it.
///
/// Sizing note: `LookupPanelController` is the sole authority on the panel's
/// frame (its hosting view clears `sizingOptions`), so this view must fill the
/// offered space rather than propose its own size.
///
/// Default arguments keep the no-argument construction working for
/// `LookupPanelController()` and the panel tests.
struct PanelRootView: View {

    let viewModel: LookupViewModel
    let onEscape: () -> Void
    let onOpenSettings: () -> Void

    init(
        viewModel: LookupViewModel = LookupViewModel(store: DictionaryStore()),
        onEscape: @escaping () -> Void = {},
        onOpenSettings: @escaping () -> Void = {}
    ) {
        self.viewModel = viewModel
        self.onEscape = onEscape
        self.onOpenSettings = onOpenSettings
    }

    /// Corner radius of the panel's clipped shape.
    private static let cornerRadius: CGFloat = 16

    var body: some View {
        // Continuous rounded shape — must be the same radius the panel clips to.
        let panelShape = RoundedRectangle(cornerRadius: Self.cornerRadius, style: .continuous)

        ZStack {
            // Behind-window blur layer — must be the bottommost layer.
            VisualEffectView()

            // Faint 1px edge — the ambient shadow already separates the panel,
            // so this is a whisper, not a hard rectangle.
            panelShape
                .strokeBorder(Color(nsColor: .separatorColor).opacity(0.5), lineWidth: 1)

            VStack(spacing: 8) {
                HStack(spacing: 8) {
                    SearchField(viewModel: viewModel)
                    GearButton { onOpenSettings() }
                }
                .padding(.horizontal, 12)
                .padding(.top, 12)

                if viewModel.phase == .results {
                    ResultsList(viewModel: viewModel)
                } else {
                    EmptyStateView(viewModel: viewModel)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .clipShape(panelShape)
        .onKeyPress(.escape) {
            onEscape()
            return .handled
        }
    }
}

// MARK: - GearButton
// AppKit-backed settings button (house rule: interactive controls are AppKit
// views). Borderless template-symbol button so the panel's look stays quiet.

private struct GearButton: NSViewRepresentable {

    let onClick: () -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeNSView(context: Context) -> NSButton {
        let button = NSButton()
        button.isBordered = false
        button.image = NSImage(
            systemSymbolName: "gearshape",
            accessibilityDescription: "Settings"
        )
        button.imagePosition = .imageOnly
        button.imageScaling = .scaleProportionallyUpOrDown
        button.toolTip = "Settings"
        button.target = context.coordinator
        button.action = #selector(Coordinator.clicked(_:))
        return button
    }

    func updateNSView(_ button: NSButton, context: Context) {
        context.coordinator.onClick = onClick
    }

    // AppKit delivers target-action on the main thread, so the coordinator can
    // hold the callback without an isolation hop.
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
    PanelRootView()
        .frame(width: 480, height: 320)
}
