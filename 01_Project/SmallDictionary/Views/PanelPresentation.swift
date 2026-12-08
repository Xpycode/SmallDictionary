import Foundation

/// Single source of truth for the lookup panel's geometry (wave 6). The view
/// layer renders to these metrics and the height function is pure, so the
/// panel's Spotlight-style resize is unit-testable headlessly — the controller
/// only ever needs `contentHeight(phase:results:)`.
enum PanelPresentation {

    // MARK: - Metrics

    static let panelWidth: CGFloat = 480
    static let searchBarHeight: CGFloat = 56
    static let dividerHeight: CGFloat = 1
    static let listVerticalPadding: CGFloat = 6
    static let rowSpacing: CGFloat = 2
    static let noMatchRowHeight: CGFloat = 40
    static let unavailableHeight: CGFloat = 96
    /// Height cap: beyond this the results area scrolls instead of growing.
    static let maxPanelHeight: CGFloat = 420

    /// Fixed result-row height: 7+7 vertical padding, one 20pt headword line
    /// and one 17pt line per translation. Rendering MUST mirror this (fixed
    /// line frames, single-line truncation) or the panel's height math drifts
    /// from the laid-out content.
    static func rowHeight(translationCount: Int) -> CGFloat {
        14 + 20 + 17 * CGFloat(translationCount)
    }

    // MARK: - Content height

    /// Desired panel height for the current lookup state. `.idle` collapses
    /// the panel to the bare search bar (Spotlight-style).
    static func contentHeight(phase: LookupViewModel.Phase, results: [LookupResult]) -> CGFloat {
        let bar = searchBarHeight
        switch phase {
        case .idle:
            return bar
        case .noMatch:
            return bar + dividerHeight + listVerticalPadding + noMatchRowHeight + listVerticalPadding
        case .databaseUnavailable:
            return bar + dividerHeight + listVerticalPadding + unavailableHeight + listVerticalPadding
        case .results:
            // An empty `.results` page cannot occur (the store publishes
            // `.noMatch` instead), but collapsing to the bar keeps the math
            // total even if that ever changes.
            guard !results.isEmpty else { return bar }
            let rowsHeight = results
                .map { rowHeight(translationCount: $0.translations.count) }
                .reduce(0) { $0 + $1 + rowSpacing } - rowSpacing
            let listHeight = listVerticalPadding + rowsHeight + listVerticalPadding
            return min(bar + dividerHeight + listHeight, maxPanelHeight)
        }
    }
}
