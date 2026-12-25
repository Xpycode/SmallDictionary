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
        var textFrame: CGRect
        let size: CGFloat
        var weight: NSFont.Weight = .regular
        // Noninteractive annotations in document coordinates, read as part of the button.
        var leadingLabel: Label?
        var tag: Label?

        var accessibleText: String {
            let word = [leadingLabel?.text, target.displayText].compactMap { $0 }.joined(separator: " ")
            let source = target.isPersonal ? "Personal translation" : nil
            return [word, tag?.text, source].compactMap { $0 }.joined(separator: ", ")
        }

        // Align with the first line even for a long note. Keep the existing 12 pt inset.
        var bookmarkFrame: CGRect? {
            guard target.isPersonal else { return nil }
            return CGRect(x: frame.maxX - 10, y: frame.minY + 14, width: 7, height: 11)
        }

        @MainActor
        func attributedText(selected: Bool) -> NSAttributedString {
            let color = target.id.isHeadword && !selected ? PanelPalette.secondary : PanelPalette.ink
            let string = NSMutableAttributedString(string: target.displayText,
                attributes: PanelPresentation.attributes(size: size, weight: weight, color: color))
            if let range = target.matchRange {
                string.addAttribute(.foregroundColor, value: PanelPresentation.matchColor(
                    accent: PanelPalette.accent, ink: PanelPalette.ink, selected: selected), range: range)
            }
            return string
        }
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

    // Selection already contains the accent. Mix in ink to keep the match legible.
    static func matchColor(accent: NSColor, ink: NSColor, selected: Bool) -> NSColor {
        guard selected else { return accent }
        return accent.usingColorSpace(.sRGB)?.blended(withFraction: 0.25, of: ink) ?? ink
    }

    static func annotation(_ text: String, origin: CGPoint, maxWidth: CGFloat, size: CGFloat = 11) -> Label {
        let natural = ceil((text as NSString).size(withAttributes: attributes(size: size)).width)
        let width = max(1, min(natural, maxWidth))
        let height = textHeight(text, width: width, size: size)
        return Label(text: text, frame: CGRect(origin: origin, size: CGSize(width: width, height: height)),
                     size: size, bold: false)
    }

    static func attributes(size: CGFloat, weight: NSFont.Weight = .regular, color: NSColor = PanelPalette.ink, prose: Bool = false) -> [NSAttributedString.Key: Any] {
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineBreakMode = prose ? .byWordWrapping : .byCharWrapping
        return [.font: NSFont.systemFont(ofSize: size, weight: weight),
                .paragraphStyle: paragraph, .foregroundColor: color]
    }

    static func textHeight(_ text: String, width: CGFloat, size: CGFloat, weight: NSFont.Weight = .regular, prose: Bool = false) -> CGFloat {
        ceil((text as NSString).boundingRect(
            with: NSSize(width: max(1, width), height: .greatestFiniteMagnitude),
            options: [.usesLineFragmentOrigin, .usesFontLeading],
            attributes: attributes(size: size, weight: weight, prose: prose)
        ).height) + 2
    }

    static func direction(_ language: DictionaryLanguage) -> String {
        language == .german ? "German → English" : "English → German"
    }

    // Fit labels into the existing row without changing its height or wrapping the spelling.
    private static func addGrammar(_ entry: LookupPresentation.Entry, to item: inout TargetFrame) {
        guard let part = entry.partOfSpeech else { return }
        let text = item.target.displayText
        let bounds = item.textFrame
        let wordWidth = ceil((text as NSString).size(withAttributes:
            attributes(size: item.size, weight: item.weight)).width) + 2
        guard wordWidth < bounds.width, !text.contains(where: { $0.isNewline }) else { return }

        func inline(_ text: String, x: CGFloat, size: CGFloat) -> Label {
            let height = textHeight(text, width: bounds.width, size: size)
            return annotation(text, origin: CGPoint(x: x, y: floor(bounds.midY - height / 2)),
                              maxWidth: bounds.width, size: size)
        }
        var start = bounds.minX
        if let article = entry.article {
            let label = inline(article, x: start, size: 13)
            if label.frame.maxX + 5 + wordWidth <= bounds.maxX {
                item.leadingLabel = label
                start = label.frame.maxX + 5
            }
        }
        let tag = inline(part, x: start + wordWidth + 6, size: 11)
        if tag.frame.maxX <= bounds.maxX { item.tag = tag }
        if item.leadingLabel != nil || item.tag != nil {
            item.textFrame = CGRect(x: start, y: bounds.minY, width: wordWidth, height: bounds.height)
        }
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
            let h = textHeight(text, width: w, size: size, weight: bold ? .semibold : .regular)
            layout.labels.append(Label(text: text, frame: CGRect(x: x, y: y, width: w, height: h), size: size, bold: bold, primary: size == 18))
            y += h
        }
        // Typing can switch an entry between exact and related results.
        // Keep both the text and the selectable bounds on the same columns.
        let leftWidth = max(1, inner * 0.42)
        let rightX = 24 + leftWidth + 12
        let rightWidth = max(1, width - 16 - rightX)
        func target(_ target: LookupPresentation.Target, x: CGFloat, width: CGFloat,
                    entry: LookupPresentation.Entry? = nil) {
            let textWidth = max(1, width - 24)
            let size: CGFloat = target.id.isHeadword ? 16 : 17
            let weight: NSFont.Weight = target.id.isHeadword ? .medium : .regular
            let inset: CGFloat = 8
            let measured = textHeight(target.displayText, width: textWidth, size: size, weight: weight)
            let h = max(40, measured + 2 * inset)
            let frame = CGRect(x: x, y: y, width: width, height: h)
            var item = TargetFrame(target: target, frame: frame,
                textFrame: CGRect(x: x + 12, y: y + inset, width: textWidth, height: h - 2 * inset),
                size: size, weight: weight)
            if let entry {
                addGrammar(entry, to: &item)
                layout.headwords.append(item)
            } else {
                layout.targets.append(item)
            }
            y += h
        }
        func row(_ entry: LookupPresentation.Entry, showDirection: Bool) {
            let top = y
            target(entry.headword, x: 16, width: leftWidth + 16, entry: entry)
            if showDirection {
                label(direction(entry.result.lang), x: 28, width: max(1, leftWidth - 8), size: 11)
            }
            let leftBottom = y
            y = top
            for item in entry.targets {
                target(item, x: rightX, width: rightWidth)
            }
            y = max(y, leftBottom) + 10
        }
        if let first = presentation.exactEntries.first {
            let language = first.result.lang
            let mixed = presentation.exactEntries.contains { $0.result.lang != language }
            label("Exact match", size: 12, bold: true)
            label(mixed ? "German ↔ English" : direction(language), size: 11)
            y += 10
            for entry in presentation.exactEntries {
                row(entry, showDirection: mixed)
            }
        }
        if let heading = presentation.relatedHeading {
            if !presentation.exactEntries.isEmpty {
                layout.dividers.append(CGRect(x: 24, y: y, width: inner, height: 1))
                y += 16
            }
            label(heading, size: 12, bold: true)
            let language = presentation.relatedLanguage
            label(language.map(direction) ?? "German ↔ English", size: 11)
            y += 10
            for entry in presentation.relatedEntries {
                row(entry, showDirection: language == nil)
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
            let h = textHeight(text, width: w, size: size, weight: bold ? .semibold : .regular, prose: true)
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
            annotation(text, origin: CGPoint(x: x + 12, y: textFrame.maxY), maxWidth: w)
        }
        let frame = CGRect(x: x, y: y, width: width, height: h + (tag?.frame.height ?? 0) + 12)
        return TargetFrame(target: row.target, frame: frame, textFrame: textFrame, size: 17, tag: tag)
    }

    static func contentHeight(phase: LookupViewModel.Phase, presentation: LookupPresentation, width: CGFloat = panelWidth, suggestionCount: Int = 0, footerHeight: CGFloat = PanelPresentation.footerHeight, previousResultsHeight: CGFloat = 0,
                              missRowHeight: CGFloat = PanelPresentation.noMatchRowHeight) -> CGFloat {
        switch phase {
        case .idle: return searchBarHeight
        case .noMatch:
            let base = searchBarHeight + dividerHeight + modeBarHeight + 2 * listVerticalPadding + missRowHeight
            let needed = base + (suggestionCount > 0
                ? suggestionHeight(count: suggestionCount) + dividerHeight + footerHeight : 0)
            return min(maxPanelHeight, max(previousResultsHeight, needed))
        case .databaseUnavailable: return searchBarHeight + dividerHeight + 2 * listVerticalPadding + unavailableHeight
        case .results:
            guard presentation.isEnabled(presentation.mode) else { return searchBarHeight }
            let document = layout(presentation, width: width).height
            return min(maxPanelHeight, searchBarHeight + 2 * dividerHeight + modeBarHeight + document + footerHeight)
        }
    }
}
