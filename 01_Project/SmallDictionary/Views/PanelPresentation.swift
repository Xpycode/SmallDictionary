import AppKit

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

    // MARK: - Result row (two columns)

    /// Row content width: panel minus the list's 6pt side insets and the
    /// row's 12pt side padding.
    static let rowContentWidth: CGFloat = panelWidth - 2 * 6 - 2 * 12
    /// Left column (original word + direction tag), ~40% of the row.
    static let headwordColumnWidth: CGFloat = 170
    static let columnGap: CGFloat = 12
    static let rowVerticalPadding: CGFloat = 7
    /// Original word: 13pt medium, secondary, wraps to at most two lines.
    static let headwordFontSize: CGFloat = 13
    static let headwordLineHeight: CGFloat = 17
    static let headwordMaxLines = 2
    /// "EN → DE" tag under the original word.
    static let directionTagLineHeight: CGFloat = 13
    /// Translations: 15pt regular, primary, one per line.
    static let translationFontSize: CGFloat = 15
    static let translationLineHeight: CGFloat = 20

    /// Lines the original word needs in the left column (1…2). Measured with
    /// the same system font the row renders, so wrapping matches the view;
    /// anything longer than two lines truncates.
    static func headwordLineCount(_ headword: String) -> Int {
        let font = NSFont.systemFont(ofSize: headwordFontSize, weight: .medium)
        func height(_ text: String) -> CGFloat {
            (text as NSString).boundingRect(
                with: NSSize(width: headwordColumnWidth, height: .greatestFiniteMagnitude),
                options: [.usesLineFragmentOrigin, .usesFontLeading],
                attributes: [.font: font]
            ).height
        }
        let lines = Int((height(headword) / height("A")).rounded())
        return min(max(lines, 1), headwordMaxLines)
    }

    /// Fixed result-row height: 7+7 vertical padding around the taller of the
    /// two columns — left: original word (17pt per line) + 13pt direction tag;
    /// right: 20pt per translation. Rendering MUST mirror this (fixed line
    /// frames) or the panel's height math drifts from the laid-out content.
    static func rowHeight(headwordLines: Int, translationCount: Int) -> CGFloat {
        let left = headwordLineHeight * CGFloat(headwordLines) + directionTagLineHeight
        let right = translationLineHeight * CGFloat(max(translationCount, 1))
        return 2 * rowVerticalPadding + max(left, right)
    }

    static func rowHeight(for result: LookupResult) -> CGFloat {
        rowHeight(
            headwordLines: headwordLineCount(result.headword),
            translationCount: result.translations.count
        )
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
                .map { rowHeight(for: $0) }
                .reduce(0) { $0 + $1 + rowSpacing } - rowSpacing
            let listHeight = listVerticalPadding + rowsHeight + listVerticalPadding
            return min(bar + dividerHeight + listHeight, maxPanelHeight)
        }
    }
}
