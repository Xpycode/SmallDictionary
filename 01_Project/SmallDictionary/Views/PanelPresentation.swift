import AppKit

/// The same measured rectangles drive native drawing, scrolling and panel sizing.
@MainActor
enum PanelPresentation {
    static let panelWidth: CGFloat = 640
    static let searchBarHeight: CGFloat = 56
    static let dividerHeight: CGFloat = 1
    static let listVerticalPadding: CGFloat = 6
    static let noMatchRowHeight: CGFloat = 40
    static let unavailableHeight: CGFloat = 96
    static let maxPanelHeight: CGFloat = 640
    static let footerHeight: CGFloat = 44
    static let suggestionHeadingHeight: CGFloat = 28
    static let suggestionRowHeight: CGFloat = 36

    static func suggestionHeight(count: Int) -> CGFloat {
        suggestionHeadingHeight + CGFloat(count) * suggestionRowHeight + listVerticalPadding
    }

    struct Label {
        let text: String
        let frame: CGRect
        let size: CGFloat
        let bold: Bool
    }
    struct TargetFrame {
        let target: LookupPresentation.Target
        let frame: CGRect
        let textFrame: CGRect
        let size: CGFloat
    }
    struct Layout {
        var labels: [Label] = []
        var targets: [TargetFrame] = []
        var dividers: [CGRect] = []
        var height: CGFloat = 0
    }

    static func attributes(size: CGFloat, bold: Bool = false, color: NSColor = .labelColor) -> [NSAttributedString.Key: Any] {
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineBreakMode = .byCharWrapping
        return [.font: NSFont.systemFont(ofSize: size, weight: bold ? .semibold : .regular),
                .paragraphStyle: paragraph, .foregroundColor: color]
    }

    static func textHeight(_ text: String, width: CGFloat, size: CGFloat, bold: Bool = false) -> CGFloat {
        ceil((text as NSString).boundingRect(
            with: NSSize(width: max(1, width), height: .greatestFiniteMagnitude),
            options: [.usesLineFragmentOrigin, .usesFontLeading],
            attributes: attributes(size: size, bold: bold)
        ).height) + 2
    }

    static func direction(_ language: DictionaryLanguage) -> String {
        language == .german ? "German → English" : "English → German"
    }

    static func layout(_ presentation: LookupPresentation, width: CGFloat) -> Layout {
        var layout = Layout()
        // Reserve room for the native overlay scroller as well as outer padding.
        let inner = max(1, width - 48)
        var y: CGFloat = 20
        func label(_ text: String, x: CGFloat = 24, width: CGFloat? = nil, size: CGFloat, bold: Bool = false) {
            let w = width ?? inner
            let h = textHeight(text, width: w, size: size, bold: bold)
            layout.labels.append(Label(text: text, frame: CGRect(x: x, y: y, width: w, height: h), size: size, bold: bold))
            y += h
        }
        func target(_ target: LookupPresentation.Target, x: CGFloat, width: CGFloat, size: CGFloat) {
            let textWidth = max(1, width - 24)
            let text = target.isHeadwordFallback ? "\(target.text) (headword; no translation)" : target.text
            let h = max(size == 21 ? 46 : 34, textHeight(text, width: textWidth, size: size) + 16)
            let frame = CGRect(x: x, y: y, width: width, height: h)
            layout.targets.append(TargetFrame(target: target, frame: frame,
                textFrame: CGRect(x: x + 12, y: y + 8, width: textWidth, height: h - 16),
                size: size))
            y += h
        }
        for entry in presentation.exactEntries {
            label("EXACT MATCH", size: 10, bold: true)
            y += 5
            let headingY = y
            let headingWidth = max(1, inner - 160)
            label(entry.result.headword, width: headingWidth, size: 18, bold: true)
            let headingBottom = y
            y = headingY + 4
            label(direction(entry.result.lang), x: 24 + headingWidth + 12, width: 148, size: 12)
            y = max(y, headingBottom) + 12
            for item in entry.targets { target(item, x: 16, width: max(1, width - 32), size: 21) }
            y += 16
        }
        if let heading = presentation.relatedHeading {
            if !presentation.exactEntries.isEmpty {
                layout.dividers.append(CGRect(x: 24, y: y, width: inner, height: 1))
                y += 16
            }
            label(heading, size: 12, bold: true)
            if let language = presentation.relatedLanguage { label(direction(language), size: 11) }
            y += 10
            let leftWidth = max(1, inner * 0.40)
            let rightX = 24 + leftWidth + 12
            let rightWidth = max(1, width - 16 - rightX)
            for entry in presentation.relatedEntries {
                let top = y
                label(entry.result.headword, width: leftWidth, size: 14)
                if presentation.relatedLanguage == nil {
                    label(direction(entry.result.lang), width: leftWidth, size: 11)
                }
                let leftBottom = y
                y = top
                for item in entry.targets { target(item, x: rightX, width: rightWidth, size: 15) }
                y = max(y, leftBottom) + 10
            }
        }
        layout.height = y + 10
        return layout
    }

    static func contentHeight(phase: LookupViewModel.Phase, presentation: LookupPresentation, width: CGFloat = panelWidth, suggestionCount: Int = 0, footerHeight: CGFloat = PanelPresentation.footerHeight) -> CGFloat {
        switch phase {
        case .idle: return searchBarHeight
        case .noMatch:
            let base = searchBarHeight + dividerHeight + 2 * listVerticalPadding + noMatchRowHeight
            return min(maxPanelHeight, base + (suggestionCount > 0
                ? suggestionHeight(count: suggestionCount) + dividerHeight + footerHeight : 0))
        case .databaseUnavailable: return searchBarHeight + dividerHeight + 2 * listVerticalPadding + unavailableHeight
        case .results:
            guard !presentation.selectableTargets.isEmpty else { return searchBarHeight }
            return min(maxPanelHeight, searchBarHeight + dividerHeight + layout(presentation, width: width).height + dividerHeight + footerHeight)
        }
    }
}
