import SwiftUI

/// Content of the lookup panel: one flat launcher search bar on top (glyph +
/// large borderless field + small gear), and below it — only when there is
/// something to show — a divider and the results list / empty state. Idle
/// collapses to the bare bar; the panel grows with its content
/// (`onHeightChange` → controller resize).
///
/// Sizing note: `LookupPanelController` is the sole authority on the panel's
/// frame (its hosting view clears `sizingOptions`), so this view must fill the
/// offered space rather than propose its own size — it only *reports* the
/// height its content wants.
///
/// Keyboard: Escape dismisses via `.onKeyPress` at this level; arrows and
/// Return are captured in the search field's editor (`doCommandBy:`) and
/// routed to the view model's selection actions.
///
/// Default arguments keep the no-argument construction working for
/// `LookupPanelController()` and the panel tests.
struct PanelRootView: View {

    let viewModel: LookupViewModel
    let onEscape: () -> Void
    let onOpenSettings: () -> Void
    /// Reports the content's desired panel height (Spotlight-style resizing).
    var onHeightChange: (CGFloat) -> Void = { _ in }

    init(
        viewModel: LookupViewModel = LookupViewModel(store: DictionaryStore()),
        onEscape: @escaping () -> Void = {},
        onOpenSettings: @escaping () -> Void = {},
        onHeightChange: @escaping (CGFloat) -> Void = { _ in }
    ) {
        self.viewModel = viewModel
        self.onEscape = onEscape
        self.onOpenSettings = onOpenSettings
        self.onHeightChange = onHeightChange
    }

    /// Corner radius of the panel's clipped shape.
    private static let cornerRadius: CGFloat = 16

    @Environment(\.colorScheme) private var colorScheme
    @State private var contentWidth: CGFloat = PanelPresentation.panelWidth

    /// Height the content currently wants — pure, derived from view-model
    /// state, so it changes exactly when the panel should resize.
    private var contentHeight: CGFloat {
        PanelPresentation.contentHeight(phase: viewModel.phase, presentation: viewModel.presentation, width: contentWidth)
    }

    var body: some View {
        // Continuous rounded shape — must be the same radius the panel clips to.
        let panelShape = RoundedRectangle(cornerRadius: Self.cornerRadius, style: .continuous)

        ZStack {
            // Behind-window blur layer — must be the bottommost layer.
            VisualEffectView()

            // Scheme-following tint over the blur: dominant enough that the
            // desktop can't wash the surface or swing text contrast, while
            // still hinting the wallpaper through (LaunchAway glass pattern).
            panelShape
                .fill(colorScheme == .dark
                      ? Color.black.opacity(0.5)
                      : Color.white.opacity(0.6))

            // Faint 1px edge — the ambient shadow already separates the panel,
            // so this is a whisper, not a hard rectangle.
            panelShape
                .strokeBorder(Color(nsColor: .separatorColor).opacity(0.5), lineWidth: 1)

            VStack(spacing: 0) {
                searchRow
                    .frame(height: PanelPresentation.searchBarHeight)

                // Divider + results area only exist when there is something
                // below the bar, so idle collapses to the bare search bar.
                if viewModel.phase != .idle {
                    Rectangle()
                        .fill(Color(nsColor: .separatorColor).opacity(0.5))
                        .frame(height: PanelPresentation.dividerHeight)

                    if viewModel.phase == .results {
                        ResultsList(viewModel: viewModel, width: contentWidth)
                        Rectangle()
                            .fill(Color(nsColor: .separatorColor).opacity(0.5))
                            .frame(height: PanelPresentation.dividerHeight)
                        ScrollView {
                            Text(footerText)
                                .font(.system(size: 11))
                                .foregroundStyle(.secondary)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .fixedSize(horizontal: false, vertical: true)
                                .padding(.horizontal, 26)
                                .padding(.vertical, 12)
                        }
                        .frame(height: PanelPresentation.footerHeight)
                    } else {
                        EmptyStateView(viewModel: viewModel)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .clipShape(panelShape)
        .background {
            GeometryReader { geometry in
                Color.clear
                    .onAppear { contentWidth = geometry.size.width }
                    .onChange(of: geometry.size.width) { _, width in contentWidth = width }
            }
        }
        .onKeyPress(.escape) {
            onEscape()
            return .handled
        }
        // Command-Comma opens Settings — the conventional shortcut, captured
        // here as a fallback because a menu-bar-less agent app has no
        // Preferences menu item to provide it (LaunchAway pattern). The
        // search field's key-equivalent handling normally consumes it first.
        .onKeyPress(keys: [","]) { press in
            guard press.modifiers.contains(.command) else { return .ignored }
            onOpenSettings()
            return .handled
        }
        // Report on appear and on every content-driven change; the controller
        // owns what happens with it (and clamps against the screen).
        .onAppear { onHeightChange(contentHeight) }
        .onChange(of: contentHeight) { _, height in onHeightChange(height) }
    }

    private var footerText: String {
        guard let target = viewModel.selectedTarget else { return "Select a translation to copy" }
        let copied = viewModel.lastCopied == LookupViewModel.CopyTarget(
            resultID: target.id.resultID, translationIndex: target.id.translationIndex)
        return "Return · Copy \(target.text)" + (copied ? " — Copied" : "")
    }

    // MARK: - Search row
    //
    // Flat launcher bar: magnifying-glass glyph, large borderless field
    // (AppKit-backed), small quiet gear at the trailing edge — no bezel box,
    // no focus ring.

    private var searchRow: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 18, weight: .light))
                .foregroundStyle(.primary.opacity(0.5))

            SearchField(
                viewModel: viewModel,
                onMoveUp: { viewModel.moveSelectionUp() },
                onMoveDown: { viewModel.moveSelectionDown() },
                onConfirm: { viewModel.confirmSelection() },
                onOpenSettings: onOpenSettings
            )

            GearButton { onOpenSettings() }
                .frame(width: 24, height: 24)
        }
        .padding(.horizontal, 18)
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
        // 14pt symbol in a fixed-size button: without the explicit symbol
        // configuration the borderless cell scales the template image up to
        // whatever frame the layout gives it (the oversized-gear bug).
        let symbolConfig = NSImage.SymbolConfiguration(pointSize: 14, weight: .regular)
        button.image = NSImage(
            systemSymbolName: "gearshape",
            accessibilityDescription: "Settings"
        )?.withSymbolConfiguration(symbolConfig)
        button.imagePosition = .imageOnly
        button.imageScaling = .scaleProportionallyDown
        // Quiet launcher gear: secondary label color, not a full-contrast icon.
        button.contentTintColor = .secondaryLabelColor
        button.toolTip = "Settings (Command-Comma)"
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
        .frame(width: 640, height: 560)
}
