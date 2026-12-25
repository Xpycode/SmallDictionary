import SwiftUI

/// Content of the lookup panel: a themed search row (icon +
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
    let onPersonalEntry: ((PersonalEditorRequest?) -> Void)?
    /// Reports the content's desired panel height (Spotlight-style resizing).
    var onHeightChange: (CGFloat) -> Void = { _ in }

    init(
        viewModel: LookupViewModel = LookupViewModel(store: DictionaryStore()),
        onConfirm: @escaping (Bool) -> Void = { _ in },
        onEscape: @escaping () -> Void = {},
        onOpenSettings: @escaping () -> Void = {},
        onPersonalEntry: ((PersonalEditorRequest?) -> Void)? = nil,
        onHeightChange: @escaping (CGFloat) -> Void = { _ in }
    ) {
        self.viewModel = viewModel
        self.onConfirm = onConfirm
        self.onEscape = onEscape
        self.onOpenSettings = onOpenSettings
        self.onPersonalEntry = onPersonalEntry
        self.onHeightChange = onHeightChange
    }

    /// Corner radius of the panel's clipped shape.
    private var cornerRadius: CGFloat {
        AppSettings.shared.theme == .languagePair ? PanelPresentation.searchBarHeight / 2 : 10
    }

    @State private var contentWidth: CGFloat = PanelPresentation.panelWidth
    @State private var previousResultsHeight: CGFloat = 0
    @State private var measuredFooterHeight: CGFloat = PanelPresentation.footerHeight

    private var footerHeight: CGFloat {
        min(120, max(PanelPresentation.footerHeight, measuredFooterHeight))
    }

    private var emptyState: EmptyStateView {
        EmptyStateView(viewModel: viewModel, width: contentWidth, open: onPersonalEntry)
    }

    private var contentHeight: CGFloat {
        if viewModel.selectedRecent != nil {
            return RecentLookups.panelHeight(count: viewModel.recents.count)
        }
        return PanelPresentation.contentHeight(phase: viewModel.phase, presentation: viewModel.presentation,
            width: contentWidth, suggestionCount: viewModel.displayedSuggestions.count,
            footerHeight: footerHeight, previousResultsHeight: previousResultsHeight,
            missRowHeight: viewModel.phase == .noMatch ? emptyState.row.height : PanelPresentation.noMatchRowHeight)
    }

    var body: some View {
        let height = contentHeight
        let panelHeight = height + (viewModel.personalDictionaryWarning == nil ? 0 : 30)
        // Continuous rounded shape — must be the same radius the panel clips to.
        let panelShape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)

        ZStack {
            panelShape.fill(Color(nsColor: PanelPalette.paper))

            VStack(spacing: 0) {
                searchRow
                    .frame(height: PanelPresentation.searchBarHeight)

                if let warning = viewModel.personalDictionaryWarning {
                    Text(warning).font(.caption).frame(height: 30)
                }

                // Divider + results area only exist when there is something
                // below the bar, so idle collapses to the bare search bar.
                if viewModel.selectedRecent != nil {
                    Rectangle()
                        .fill(Color(nsColor: .separatorColor).opacity(0.5))
                        .frame(height: PanelPresentation.dividerHeight)
                    RecentLookups(model: viewModel)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if viewModel.phase != .idle {
                    Rectangle()
                        .fill(Color(nsColor: .separatorColor).opacity(0.5))
                        .frame(height: PanelPresentation.dividerHeight)

                    if viewModel.phase == .results || viewModel.phase == .noMatch {
                        ModeBar(viewModel: viewModel, width: contentWidth)
                    }
                    if viewModel.phase == .results {
                        ResultsList(viewModel: viewModel, width: contentWidth)
                    } else {
                        emptyState
                            .frame(height: viewModel.phase == .noMatch
                                ? emptyState.row.height + 2 * PanelPresentation.listVerticalPadding : nil)
                        if !viewModel.displayedSuggestions.isEmpty {
                            SuggestionList(viewModel: viewModel, width: contentWidth)
                        } else if viewModel.phase == .noMatch {
                            Spacer(minLength: 0)
                        }
                    }
                    if viewModel.phase == .results || !viewModel.displayedSuggestions.isEmpty {
                        Rectangle()
                            .fill(Color(nsColor: .separatorColor).opacity(0.5))
                            .frame(height: PanelPresentation.dividerHeight)
                        ScrollView([.horizontal, .vertical]) {
                            ViewThatFits(in: .horizontal) {
                                footerHints(showPrimaryWord: true, showAlternateWord: true)
                                footerHints(showPrimaryWord: true, showAlternateWord: false)
                                footerHints(showPrimaryWord: false, showAlternateWord: false)
                            }
                                .multilineTextAlignment(.center)
                                .font(.system(size: 11))
                                .foregroundStyle(Color(nsColor: PanelPalette.ink).opacity(0.88))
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
        // Native controls cache their initial colors. Settings dismisses the
        // panel, so remount them on theme changes while retaining the model.
        .id(AppSettings.shared.theme)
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
        // Hold the last results height through consecutive misses. Clearing resets it.
        .onChange(of: viewModel.phase == .noMatch ? nil : height, initial: true) { _, measured in
            guard let measured else { return }
            previousResultsHeight = viewModel.phase == .results ? measured : 0
        }
        .onChange(of: panelHeight, initial: true) { _, height in onHeightChange(height) }
    }

    private func shortcutKeycap(_ title: String) -> some View {
        Text(title)
            .fontWeight(.medium)
            .foregroundStyle(Color(nsColor: PanelPalette.ink))
            .padding(.horizontal, 6)
            .padding(.vertical, 3)
            .background {
                RoundedRectangle(cornerRadius: 3)
                    .fill(Color(nsColor: PanelPalette.ink).opacity(0.12))
            }
            .fixedSize()
    }

    private var returnAction: ReturnAction { AppSettings.shared.returnAction }

    private func footerHints(showPrimaryWord: Bool, showAlternateWord: Bool) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 18) {
            HStack(alignment: .firstTextBaseline, spacing: 7) {
                if viewModel.footerAction != .selectSuggestion {
                    shortcutKeycap("Return")
                }
                if !showPrimaryWord, case .copyAndLookUp = viewModel.footerAction {
                    Text(returnAction.title)
                } else {
                    footerText
                }
            }
            if case .copyAndLookUp(let word) = viewModel.footerAction {
                HStack(alignment: .firstTextBaseline, spacing: 7) {
                    shortcutKeycap("Command-Return")
                    if showAlternateWord {
                        actionText(returnAction.alternate, word: word)
                    } else {
                        Text(returnAction.alternate.title)
                    }
                }
            }
        }
        .fixedSize(horizontal: true, vertical: true)
    }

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

    @ViewBuilder private var themeMark: some View {
        switch AppSettings.shared.theme {
        case .bookSpine:
            Color(nsColor: PanelPalette.spine)
                .frame(width: 56)
                .overlay {
                    Text("æ")
                        .font(.custom("Baskerville-SemiBold", fixedSize: 41))
                        .foregroundStyle(Color(nsColor: PanelPalette.ivory))
                        .offset(y: -2)
                }
        case .indigoBookmark:
            Text("æ")
                .font(.custom("Baskerville-SemiBold", fixedSize: 33))
                .foregroundStyle(Color(nsColor: PanelPalette.paper))
                .offset(y: -7)
                .frame(width: 36, height: 49)
                .background(Color(nsColor: PanelPalette.accent))
                .clipShape(Bookmark())
                .frame(maxHeight: .infinity, alignment: .top)
                .padding(.leading, 21)
        case .languagePair:
            Text("DE ↔ EN")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Color(nsColor: PanelPalette.accent))
                .fixedSize()
                .padding(.leading, 23)
                .padding(.trailing, 18)
                .frame(height: 30)
                .overlay(alignment: .trailing) {
                    Rectangle().fill(Color(nsColor: PanelPalette.secondary).opacity(0.35)).frame(width: 1)
                }
        }
    }

    private var searchRow: some View {
        HStack(spacing: 18) {
            themeMark
                .accessibilityHidden(true)

            BackButton(model: viewModel)
                .frame(width: BackButton.side, height: BackButton.side)

            SearchField(
                viewModel: viewModel,
                onMoveUp: { viewModel.moveSelectionUp(width: contentWidth) },
                onMoveDown: { viewModel.moveSelectionDown(width: contentWidth) },
                onConfirm: onConfirm,
                shortcutHelp: footerAccessibilityLabel,
                onOpenSettings: onOpenSettings,
                onPersonalAdd: onPersonalEntry.map { open in { open(viewModel.addPersonalRequest) } },
                onPersonalEdit: onPersonalEntry.map { open in {
                    guard let request = viewModel.editPersonalRequest else { return false }
                    open(request)
                    return true
                } },
                onEscape: onEscape
            )

            if let open = onPersonalEntry {
                PersonalDictionaryActions { open(nil) }
                    .frame(width: 26, height: 24)
            }
            GearButton { onOpenSettings() }
                .frame(width: 24, height: 24)
        }
        .padding(.trailing, 18)
    }
}

private struct Bookmark: Shape {
    func path(in rect: CGRect) -> Path {
        Path { path in
            path.move(to: rect.origin)
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
            path.addLine(to: CGPoint(x: rect.midX, y: rect.maxY - 10))
            path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
            path.closeSubpath()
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
        button.contentTintColor = PanelPalette.secondary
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
        .frame(width: PanelPresentation.panelWidth, height: 560)
}
