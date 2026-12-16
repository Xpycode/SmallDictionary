import AppKit

/// The same measured rectangles drive native drawing, scrolling and panel sizing.
@MainActor
enum PanelPresentation {
    static let panelWidth: CGFloat = 608
    static let searchBarHeight: CGFloat = 68
    static let modeBarHeight: CGFloat = 38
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
        var primary = false
        var prose = false
    }
    struct TargetFrame {
        let target: LookupPresentation.Target
        let frame: CGRect
        let textFrame: CGRect
        let size: CGFloat
        var tag: Label?
    }
    struct Layout {
        var labels: [Label] = []
        var headwords: [TargetFrame] = []
        var targets: [TargetFrame] = []
        var dividers: [CGRect] = []
        var height: CGFloat = 0

        /// A tag or a multiline word changes height, but not the row's top.
        var synonymRows: [[LookupPresentation.TargetID]] {
            var rows: [[LookupPresentation.TargetID]] = []
            var top: CGFloat?
            for item in targets {
                if item.frame.minY != top {
                    top = item.frame.minY
                    rows.append([])
                }
                rows[rows.count - 1].append(item.target.id)
            }
            return rows
        }
    }

    static func attributes(size: CGFloat, bold: Bool = false, color: NSColor = PanelPalette.ink, prose: Bool = false) -> [NSAttributedString.Key: Any] {
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineBreakMode = prose ? .byWordWrapping : .byCharWrapping
        return [.font: NSFont.systemFont(ofSize: size, weight: bold ? .semibold : .regular),
                .paragraphStyle: paragraph, .foregroundColor: color]
    }

    static func textHeight(_ text: String, width: CGFloat, size: CGFloat, bold: Bool = false, prose: Bool = false) -> CGFloat {
        ceil((text as NSString).boundingRect(
            with: NSSize(width: max(1, width), height: .greatestFiniteMagnitude),
            options: [.usesLineFragmentOrigin, .usesFontLeading],
            attributes: attributes(size: size, bold: bold, prose: prose)
        ).height) + 2
    }

    static func direction(_ language: DictionaryLanguage) -> String {
        language == .german ? "German → English" : "English → German"
    }

    static func layout(_ presentation: LookupPresentation, width: CGFloat) -> Layout {
        guard presentation.mode == .translations else {
            return wordInfoLayout(presentation, width: width)
        }
        var layout = Layout()
        // Reserve room for the native overlay scroller as well as outer padding.
        let inner = max(1, width - 48)
        var y: CGFloat = 20
        func label(_ text: String, x: CGFloat = 24, width: CGFloat? = nil, size: CGFloat, bold: Bool = false) {
            let w = width ?? inner
            let h = textHeight(text, width: w, size: size, bold: bold)
            layout.labels.append(Label(text: text, frame: CGRect(x: x, y: y, width: w, height: h), size: size, bold: bold, primary: size == 18))
            y += h
        }
        func exactHeading(_ entry: LookupPresentation.Entry, width: CGFloat) {
            let size: CGFloat = 18
            let h = textHeight(entry.headword.displayText, width: width, size: size, bold: true)
            let text = CGRect(x: 24, y: y, width: width, height: h)
            layout.headwords.append(TargetFrame(target: entry.headword,
                frame: text.insetBy(dx: -8, dy: -4), textFrame: text, size: size))
            y += h + 4
        }
        func target(_ target: LookupPresentation.Target, x: CGFloat, width: CGFloat, size: CGFloat) {
            let textWidth = max(1, width - 24)
            let text = target.displayText
            let h = max(size == 21 ? 46 : 34, textHeight(text, width: textWidth, size: size) + 16)
            let frame = CGRect(x: x, y: y, width: width, height: h)
            let item = TargetFrame(target: target, frame: frame,
                textFrame: CGRect(x: x + 12, y: y + 8, width: textWidth, height: h - 16),
                size: size)
            if target.id.isHeadword {
                layout.headwords.append(item)
            } else {
                layout.targets.append(item)
            }
            y += h
        }
        for entry in presentation.exactEntries {
            label("EXACT MATCH", size: 10, bold: true)
            y += 5
            let headingY = y
            let headingWidth = max(1, inner - 160)
            exactHeading(entry, width: headingWidth)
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
            let leftWidth = max(1, inner * 0.42)
            let rightX = 24 + leftWidth + 12
            let rightWidth = max(1, width - 16 - rightX)
            for entry in presentation.relatedEntries {
                let top = y
                // Both columns share text metrics, insets and selection bounds.
                target(entry.headword, x: 16, width: leftWidth + 16, size: 15)
                if presentation.relatedLanguage == nil {
                    label(direction(entry.result.lang), x: 28, width: max(1, leftWidth - 8), size: 11)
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

    private static func wordInfoLayout(_ page: LookupPresentation, width: CGFloat) -> Layout {
        var layout = Layout()
        let inner = max(1, width - 48)
        var y: CGFloat = 14

        func label(_ text: String, size: CGFloat, bold: Bool = false, primary: Bool = false,
                   indent: CGFloat = 0, columnWidth: CGFloat? = nil) {
            let w = max(1, columnWidth ?? (inner - indent))
            let h = textHeight(text, width: w, size: size, bold: bold, prose: true)
            layout.labels.append(Label(text: text, frame: CGRect(x: 24 + indent, y: y, width: w, height: h),
                                       size: size, bold: bold, primary: primary, prose: true))
            y += h
        }

        func divider() {
            layout.dividers.append(CGRect(x: 24, y: y, width: inner, height: 1))
            y += 12
        }

        func heading(_ title: String, key: WordInfo.Key) {
            if !layout.labels.isEmpty { divider() }
            let language = key.language == .german ? "German" : "English"
            label("\(title) \(key.headword) · \(language)", size: 15, bold: true, primary: true)
            y += 10
        }

        if page.mode == .origins {
            for section in page.originSections {
                heading("Origin of", key: section.key)
                for (index, origin) in section.origins.enumerated() {
                    let top = y
                    label(String(index + 1), size: 14, bold: true, columnWidth: 24)
                    let numberBottom = y
                    y = top
                    label(origin.text, size: 15, primary: true, indent: 28)
                    y = max(numberBottom, y) + 10
                }
                var seen = Set<String>()
                let titles = section.origins.map(\.sourceTitle).filter { seen.insert($0).inserted }
                label("Wiktionary · CC BY-SA 4.0", size: 11)
                for title in titles {
                    let slug = title.replacingOccurrences(of: " ", with: "_")
                    let allowed = CharacterSet.urlPathAllowed.subtracting(CharacterSet(charactersIn: "/"))
                    let path = slug.addingPercentEncoding(withAllowedCharacters: allowed) ?? slug
                    label("https://en.wiktionary.org/wiki/" + path, size: 11)
                }
                y += 16
            }
        } else {
            for section in page.synonymSections {
                heading("Synonyms of", key: section.key)
                for (index, group) in section.groups.enumerated() {
                    if index > 0 { divider() }
                    if let gloss = group.gloss {
                        label(gloss, size: 13, bold: true)
                        y += 5
                    }
                    // Horizontal navigation follows reading order, vertical follows row tops.
                    var relation: WordInfo.Relation?
                    var x: CGFloat = 16
                    var bottom = y
                    for row in group.rows {
                        if relation != row.relation {
                            if relation != nil {
                                y = bottom + 6
                                x = 16
                            }
                            switch row.relation {
                            case .synonym:
                                if relation != nil { label("Synonyms", size: 12, bold: true) }
                            case .similar: label("Similar", size: 12, bold: true)
                            case .opposite: label("Opposites", size: 12, bold: true)
                            }
                            relation = row.relation
                        }
                        let w = min(max(1, width - 32), termWidth(row))
                        if x > 16 && x + w > width - 16 {
                            x = 16
                            y = bottom + 3
                        }
                        let item = termFrame(row, x: x, y: y, width: w)
                        layout.targets.append(item)
                        bottom = max(bottom, item.frame.maxY)
                        x = item.frame.maxX + 4
                    }
                    y = bottom + 12
                }
            }
        }
        layout.height = y
        return layout
    }

    private static func termWidth(_ row: LookupPresentation.TermRow) -> CGFloat {
        func naturalWidth(_ text: String, size: CGFloat) -> CGFloat {
            ceil((text as NSString).size(withAttributes: attributes(size: size)).width)
        }
        let tagWidth = row.tag.map { naturalWidth($0, size: 11) } ?? 0
        return max(naturalWidth(row.target.text, size: 17), tagWidth) + 26
    }

    private static func termFrame(_ row: LookupPresentation.TermRow, x: CGFloat, y: CGFloat,
                                  width: CGFloat) -> TargetFrame {
        let w = max(1, width - 24)
        let h = textHeight(row.target.text, width: w, size: 17)
        let textFrame = CGRect(x: x + 12, y: y + 6, width: w, height: h)
        let tag = row.tag.map { text in
            let frame = CGRect(x: x + 12, y: textFrame.maxY, width: w, height: textHeight(text, width: w, size: 11))
            return Label(text: text, frame: frame, size: 11, bold: false)
        }
        let frame = CGRect(x: x, y: y, width: width, height: h + (tag?.frame.height ?? 0) + 12)
        return TargetFrame(target: row.target, frame: frame, textFrame: textFrame, size: 17, tag: tag)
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
            guard presentation.isEnabled(presentation.mode) else { return searchBarHeight }
            let bar = presentation.showsModeBar ? modeBarHeight : 0
            let document = layout(presentation, width: width).height
            return min(maxPanelHeight, searchBarHeight + 2 * dividerHeight + bar + document + footerHeight)
        }
    }
}
