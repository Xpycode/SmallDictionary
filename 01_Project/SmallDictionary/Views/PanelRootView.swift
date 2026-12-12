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
/// Keyboard: Escape uses the field delegate, with `.onKeyPress` as a
/// handled fallback here. Both route to the same owner decision. Arrows and
/// Return are captured in the search field's editor (`doCommandBy:`) and
/// routed to the view model's selection actions.
///
/// Default arguments keep the no-argument construction working for
/// `LookupPanelController()` and the panel tests.
struct PanelRootView: View {

    let viewModel: LookupViewModel
    let onConfirm: (Bool) -> Void
    let onEscape: () -> Void
    let onOpenSettings: () -> Void
    /// Reports the content's desired panel height (Spotlight-style resizing).
    var onHeightChange: (CGFloat) -> Void = { _ in }

    init(
        viewModel: LookupViewModel = LookupViewModel(store: DictionaryStore()),
        onConfirm: @escaping (Bool) -> Void = { _ in },
        onEscape: @escaping () -> Void = {},
        onOpenSettings: @escaping () -> Void = {},
        onHeightChange: @escaping (CGFloat) -> Void = { _ in }
    ) {
        self.viewModel = viewModel
        self.onConfirm = onConfirm
        self.onEscape = onEscape
        self.onOpenSettings = onOpenSettings
        self.onHeightChange = onHeightChange
    }

    /// Corner radius of the panel's clipped shape.
    private static let cornerRadius: CGFloat = 16

    @Environment(\.colorScheme) private var colorScheme
    @State private var contentWidth: CGFloat = PanelPresentation.panelWidth
    @State private var measuredFooterHeight: CGFloat = PanelPresentation.footerHeight

    private var footerHeight: CGFloat {
        min(120, max(PanelPresentation.footerHeight, measuredFooterHeight))
    }

    /// Height the content currently wants — pure, derived from view-model
    /// state, so it changes exactly when the panel should resize.
    private var contentHeight: CGFloat {
        PanelPresentation.contentHeight(phase: viewModel.phase, presentation: viewModel.presentation, width: contentWidth, suggestionCount: viewModel.suggestions.count, footerHeight: footerHeight)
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
                        if viewModel.presentation.showsModeBar {
                            ModeBar(viewModel: viewModel, width: contentWidth)
                        }
                        ResultsList(viewModel: viewModel, width: contentWidth)
                    } else {
                        EmptyStateView(viewModel: viewModel)
                            .frame(height: viewModel.phase == .noMatch
                                ? PanelPresentation.noMatchRowHeight + 2 * PanelPresentation.listVerticalPadding : nil)
                        if !viewModel.suggestions.isEmpty {
                            SuggestionList(viewModel: viewModel, width: contentWidth)
                        }
                    }
                    if viewModel.phase == .results || !viewModel.suggestions.isEmpty {
                        Rectangle()
                            .fill(Color(nsColor: .separatorColor).opacity(0.5))
                            .frame(height: PanelPresentation.dividerHeight)
                        ScrollView([.horizontal, .vertical]) {
                            HStack(alignment: .firstTextBaseline, spacing: 18) {
                                HStack(alignment: .firstTextBaseline, spacing: 7) {
                                    if viewModel.footerAction != .selectSuggestion {
                                        shortcutKeycap("Return")
                                    }
                                    footerText
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                                if case .copyAndLookUp(let word) = viewModel.footerAction {
                                    HStack(alignment: .firstTextBaseline, spacing: 7) {
                                        shortcutKeycap("Command-Return")
                                        actionText(returnAction.alternate, word: word)
                                            .fixedSize(horizontal: false, vertical: true)
                                    }
                                }
                            }
                                .multilineTextAlignment(.center)
                                .font(.system(size: 11))
                                .foregroundStyle(colorScheme == .dark ? Color.primary.opacity(0.88) : Color.secondary)
                                // Keep both hints in one row even on unusually narrow screens.
                                // Horizontal scrolling preserves readable text below this width.
                                .frame(width: max(540, contentWidth - 52))
                                .frame(minHeight: 24)
                                .padding(.horizontal, 26)
                                .padding(.vertical, 10)
                                .onGeometryChange(for: CGFloat.self) { geometry in
                                    geometry.size.height
                                } action: { height in
                                    measuredFooterHeight = height
                                }
                                .accessibilityElement(children: .ignore)
                                .accessibilityLabel(footerAccessibilityLabel)
                        }
                        .frame(height: footerHeight)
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

    private func shortcutKeycap(_ title: String) -> some View {
        Text(title)
            .fontWeight(.medium)
            .foregroundStyle(colorScheme == .dark ? Color.primary : Color.secondary)
            .padding(.horizontal, 6)
            .padding(.vertical, 3)
            .background {
                RoundedRectangle(cornerRadius: 3)
                    .fill(colorScheme == .dark ? Color.white.opacity(0.17) : Color.black.opacity(0.07))
            }
            .fixedSize()
    }

    private var returnAction: ReturnAction { AppSettings.shared.returnAction }

    private func actionText(_ action: ReturnAction, word: String) -> Text {
        switch action {
        case .lookUp: Text("Look up ") + Text(word).bold()
        case .copy: Text("Copy ") + Text(word).bold() + Text(" and close")
        }
    }

    private var footerText: Text {
        switch viewModel.footerAction {
        case .lookUpSuggestion(let word): Text("Look up ") + Text(word).bold()
        case .selectSuggestion: Text("Use arrow keys to select a suggestion")
        case .close: Text("Close panel")
        case .copyAndLookUp(let word): actionText(returnAction, word: word)
        }
    }

    private var footerAccessibilityLabel: String {
        switch viewModel.footerAction {
        case .lookUpSuggestion(let word): "Return to look up \(word)"
        case .selectSuggestion: "Use arrow keys to select a suggestion"
        case .close: "Return to close panel"
        case .copyAndLookUp(let word):
            returnAction == .lookUp
                ? "Return to look up \(word). Command-Return to copy \(word) and close"
                : "Return to copy \(word) and close. Command-Return to look up \(word)"
        }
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
                onConfirm: onConfirm,
                shortcutHelp: footerAccessibilityLabel,
                onOpenSettings: onOpenSettings,
                onEscape: onEscape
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
