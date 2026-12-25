import AppKit
import XCTest
@testable import SmallDictionaryTestSupport

/// Geometry and offscreen native views; no windows, application launch, or system pasteboard.
@MainActor
final class PanelPresentationTests: XCTestCase {
    private func result(_ word: String, _ translations: [String], lang: DictionaryLanguage = .english) -> LookupResult {
        LookupResult(lang: lang, headword: word, translations: translations, maxScore: nil, relImportance: nil)
    }

    func testSharedExactHeadingPreservesEntriesAndMeasuredRows() throws {
        let german = "German → English"
        let english = "English → German"
        let verb = result("übersetzen", ["translate", "ferry"], lang: .german)
        let noun = result("Übersetzen", [String(repeating: "translation ", count: 10)], lang: .german)
        let phrase = result("frei übersetzen", ["paraphrase"], lang: .german)
        let bank = result("Bank", ["bench", "bank"], lang: .german)
        let cases: [(String, [LookupResult], [String])] = [
            ("übersetzen", [verb, noun], ["Exact match", german]),
            ("übersetzen", [phrase, verb, noun], ["Exact match", german, "Related phrases", german]),
            ("bank", [bank, result("bank", ["Bank"])], ["Exact match", "German ↔ English", german, english]),
            ("bank", [bank, result("Bankhaus", ["bank"], lang: .german)],
             ["Exact match", german, "Related matches", german]),
            ("üb", [verb, noun], ["Matches", german])
        ]
        for width in [PanelPresentation.panelWidth, 400] {
            XCTAssertTrue(PanelPresentation.layout(.empty, width: width).labels.isEmpty)
            let prefix = PanelPresentation.layout(LookupPresentation(query: "üb", results: [verb]), width: width)
            let first = try XCTUnwrap(prefix.targets.first)
            let left = try XCTUnwrap(prefix.headwords.first)
            for (query, results, labels) in cases {
                let page = LookupPresentation(query: query, results: results, generation: 42)
                let layout = PanelPresentation.layout(page, width: width)
                XCTAssertEqual(layout.labels.map(\.text), labels)
                XCTAssertEqual(layout.headwords.map(\.target.id), page.headwords.map(\.id))
                XCTAssertEqual(layout.targets.map(\.target.id), page.selectableTargets.map(\.id))
                XCTAssertEqual(layout.headwords.first?.frame.minY, left.frame.minY)
                XCTAssertEqual(layout.targets.first?.frame.minY, first.frame.minY)
                for word in layout.headwords {
                    XCTAssertEqual(word.size, 16)
                    XCTAssertEqual(word.weight, .medium)
                    XCTAssertEqual(word.frame.minX, left.frame.minX)
                    XCTAssertGreaterThanOrEqual(word.frame.height, 40)
                }
                for item in layout.targets {
                    XCTAssertEqual(item.size, 17)
                    XCTAssertEqual(item.weight, .regular)
                    XCTAssertEqual(item.frame.minX, first.frame.minX)
                    XCTAssertGreaterThanOrEqual(item.frame.height, 40)
                    if item.target.text.count > 100 { XCTAssertGreaterThan(item.frame.height, 40) }
                }
            }
        }
    }

    private func render(_ button: NSButton) throws -> CGContext {
        let width = Int(button.bounds.width * 2), height = Int(button.bounds.height * 2)
        let bitmap = try XCTUnwrap(CGContext(data: nil, width: width, height: height, bitsPerComponent: 8,
            bytesPerRow: width * 4, space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        bitmap.translateBy(x: 0, y: CGFloat(height))
        bitmap.scaleBy(x: 2, y: -2)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: bitmap, flipped: true)
        button.draw(button.bounds)
        NSGraphicsContext.restoreGraphicsState()
        return bitmap
    }

    func testTintOnSingleLineAndWrappedOriginalsPreservesGeometry() throws {
        for width in [PanelPresentation.panelWidth, 400] {
            for word in ["Velo", "Velo " + String(repeating: "Fahrrad ", count: 10)] {
                let rows = [result(word, ["Velo"], lang: .german)]
                let page = LookupPresentation(query: "vel", results: rows)
                let plain = LookupPresentation(query: "none", results: rows)
                let layout = PanelPresentation.layout(page, width: width)
                let reference = PanelPresentation.layout(plain, width: width)
                let item = try XCTUnwrap(layout.headwords.first)
                XCTAssertEqual(item.frame, reference.headwords.first?.frame)
                XCTAssertEqual(item.textFrame, reference.headwords.first?.textFrame)
                XCTAssertEqual(layout.height, reference.height)
                XCTAssertEqual(item.frame.height > 40, word.count > 4)
                for selected in [true, false] {
                    let text = item.attributedText(selected: selected)
                    XCTAssertEqual(text.string, word == "Velo" ? "Velo (Switzerland)" : word)
                    var range = NSRange()
                    let tint = try XCTUnwrap(text.attribute(.foregroundColor, at: 0, effectiveRange: &range) as? NSColor)
                    XCTAssertEqual(range, NSRange(location: 0, length: 3))
                    XCTAssertEqual(tint, PanelPresentation.matchColor(accent: PanelPalette.accent, ink: PanelPalette.ink, selected: selected))
                    XCTAssertEqual(text.attribute(.font, at: 0, effectiveRange: nil) as? NSFont,
                                   NSFont.systemFont(ofSize: 16, weight: .medium))
                    let scroll = ResultScrollView.make()
                    func pixels(_ source: LookupPresentation) throws -> Data {
                        scroll.render(source, selected: selected ? item.target.id : nil, width: width) { _ in }
                        let button = try XCTUnwrap(scroll.documentView?.subviews.compactMap { $0 as? NSButton }.first)
                        let bitmap = try render(button)
                        return Data(bytes: try XCTUnwrap(bitmap.data), count: bitmap.height * bitmap.bytesPerRow)
                    }
                    XCTAssertNotEqual(try pixels(page), try pixels(plain))
                }
            }
        }
    }

    func testBookmarkStaysInInsetForSingleLineAndWrappedTranslations() throws {
        for width in [PanelPresentation.panelWidth, 400] {
            for word in ["Velo", String(repeating: "Fahrrad ", count: 10)] {
                var row = result("bike", [word, "Rad"])
                let restored = LookupPresentation(query: "bike", results: [row])
                row.personalEntries[word] = PersonalDictionaryEntry(language: .english, headword: "bike", translation: word)
                let saved = LookupPresentation(query: "bike", results: [row])
                let layout = PanelPresentation.layout(saved, width: width)
                let plain = PanelPresentation.layout(restored, width: width)
                XCTAssertEqual(layout.height, plain.height)
                XCTAssertEqual(layout.targets.map(\.frame), plain.targets.map(\.frame))
                XCTAssertEqual(layout.targets.map(\.textFrame), plain.targets.map(\.textFrame))
                XCTAssertNil(layout.headwords.first?.bookmarkFrame)
                XCTAssertNil(layout.targets.last?.bookmarkFrame)
                XCTAssertNil(plain.targets.first?.bookmarkFrame)
                let item = try XCTUnwrap(layout.targets.first)
                let mark = try XCTUnwrap(item.bookmarkFrame)
                XCTAssertTrue(item.frame.contains(mark))
                XCTAssertGreaterThan(mark.minX, item.textFrame.maxX)
                XCTAssertEqual(item.frame.height > 40, word.count > 4)
                XCTAssertEqual(item.target.text, word)
                for selected in [true, false] {
                    let scroll = ResultScrollView.make()
                    for page in [saved, restored] {
                        scroll.render(page, selected: selected ? item.target.id : nil, width: width) { _ in }
                        let button = try XCTUnwrap(scroll.documentView?.subviews.compactMap { $0 as? NSButton }
                            .dropFirst().first)
                        let marked = page == saved
                        let suffix = marked ? ", Personal translation" : ""
                        XCTAssertEqual(button.accessibilityLabel(), "Select " + item.target.displayText + suffix)
                        let bitmap = try render(button)
                        let bytes = try XCTUnwrap(bitmap.data).assumingMemoryBound(to: UInt8.self)
                        // Sample inside the bookmark, away from the notch and translucent selection.
                        let x = Int((mark.midX - item.frame.minX) * 2)
                        // render(_:) already flips the context into top-down bitmap rows.
                        let y = Int((mark.midY - item.frame.minY) * 2)
                        XCTAssertEqual(bytes[y * bitmap.bytesPerRow + x * 4 + 3] > 180, marked)
                    }
                }
            }
        }
    }

    func testGrammarFollowsCaseSensitiveEntriesAcrossExactAndPrefixMatches() throws {
        var verb = result("übersetzen", ["translate"], lang: .german)
        var noun = result("Übersetzen", ["translation"], lang: .german)
        verb.grammar = .init(partOfSpeech: .verb, article: nil)
        noun.grammar = .init(partOfSpeech: .noun, article: .das)
        var previous: [CGRect]?
        for query in ["übersetzen", "über"] {
            let page = LookupPresentation(query: query, results: [verb, noun])
            let layout = PanelPresentation.layout(page, width: PanelPresentation.panelWidth)
            XCTAssertEqual(layout.headwords.map(\.accessibleText), ["übersetzen, verb", "das Übersetzen, noun"])
            XCTAssertEqual(layout.headwords.map(\.target.text), ["übersetzen", "Übersetzen"])
            XCTAssertEqual(layout.targets.map(\.accessibleText), ["translate", "translation"])
            let frames = layout.headwords.map(\.textFrame)
            if let previous { XCTAssertEqual(previous, frames) }
            previous = frames
            let item = try XCTUnwrap(layout.headwords.last)
            let article = try XCTUnwrap(item.leadingLabel)
            let tag = try XCTUnwrap(item.tag)
            XCTAssertTrue(item.frame.contains(article.frame))
            XCTAssertTrue(item.frame.contains(tag.frame))
            XCTAssertLessThan(article.frame.maxX, item.textFrame.minX)
            XCTAssertLessThan(item.textFrame.maxX, tag.frame.minX)
            XCTAssertEqual(item.frame.height, 40)
            for selected in [true, false] {
                XCTAssertEqual(item.attributedText(selected: selected).string, "Übersetzen")
                let scroll = ResultScrollView.make()
                scroll.render(page, selected: selected ? item.target.id : nil, width: PanelPresentation.panelWidth) { _ in }
                let button = try XCTUnwrap(scroll.documentView?.subviews.compactMap { $0 as? NSButton }.dropFirst().first)
                XCTAssertEqual(button.accessibilityLabel(), "Select original das Übersetzen, noun")
                let bitmap = try render(button)
                let bytes = try XCTUnwrap(bitmap.data).assumingMemoryBound(to: UInt8.self)
                for label in [article, tag] {
                    let rect = label.frame.offsetBy(dx: -item.frame.minX, dy: -item.frame.minY)
                    let hasInk = (Int(rect.minY * 2)..<Int(rect.maxY * 2)).contains { y in
                        (Int(rect.minX * 2)..<Int(rect.maxX * 2)).contains { x in
                            bytes[y * bitmap.bytesPerRow + x * 4 + 3] > 100
                        }
                    }
                    XCTAssertTrue(hasInk)
                }
            }
        }
    }

    func testGrammarKeepsAmbiguousArticleAbsentAndYieldsToSpelling() throws {
        var band = result("Band", ["volume"], lang: .german)
        band.grammar = .init(partOfSpeech: .noun, article: nil)
        let page = LookupPresentation(query: "Band", results: [band])
        XCTAssertEqual(PanelPresentation.layout(page, width: 400).headwords.first?.accessibleText, "Band, noun")
        var long = result("Bundesverfassungsgericht", ["court"], lang: .german)
        let plain = LookupPresentation(query: "Bund", results: [long])
        long.grammar = .init(partOfSpeech: .noun, article: .das)
        let annotated = LookupPresentation(query: "Bund", results: [long])
        let item = try XCTUnwrap(PanelPresentation.layout(annotated, width: 400).headwords.first)
        let original = try XCTUnwrap(PanelPresentation.layout(plain, width: 400).headwords.first)
        XCTAssertNil(item.leadingLabel)
        XCTAssertNil(item.tag)
        XCTAssertEqual(item.textFrame, original.textFrame)
        XCTAssertEqual(item.frame, original.frame)
    }

    func testVisibleInkIsCenteredInSelectedTranslation() throws {
        for word in ["Main", "hauptsächlich"] {
            let page = LookupPresentation(query: "main", results: [result("main", [word])])
            let scroll = ResultScrollView.make()
            let id = try XCTUnwrap(page.selectableTargets.first?.id)
            scroll.render(page, selected: id, width: 400) { _ in }
            let button = try XCTUnwrap(scroll.documentView?.subviews.compactMap { $0 as? NSButton }.first { $0.state == .on })
            let bitmap = try render(button)
            let width = bitmap.width, height = bitmap.height
            let bytes = try XCTUnwrap(bitmap.data).assumingMemoryBound(to: UInt8.self)
            // Ink is opaque; the selection fill has 19 percent opacity.
            let rows = (0..<height).filter { row in
                (0..<width).contains { x in bytes[(row * width + x) * 4 + 3] > 180 }
            }
            let top = try XCTUnwrap(rows.first), bottom = try XCTUnwrap(rows.last)
            XCTAssertEqual(Double(top), Double(height - 1 - bottom), accuracy: 2, word)
        }
    }

    func testThemeContrastInBothAppearances() throws {
        func luminance(_ color: NSColor) -> CGFloat {
            func linear(_ value: CGFloat) -> CGFloat {
                value <= 0.04045 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
            }
            return 0.2126 * linear(color.redComponent) + 0.7152 * linear(color.greenComponent)
                + 0.0722 * linear(color.blueComponent)
        }
        for theme in PanelTheme.allCases {
            let colors = PanelPalette.palette(for: theme)
            for name in [NSAppearance.Name.aqua, .darkAqua] {
                let appearance = try XCTUnwrap(NSAppearance(named: name))
                appearance.performAsCurrentDrawingAppearance {
                    guard let paper = colors.paper.usingColorSpace(.sRGB),
                          let selection = colors.selection.usingColorSpace(.sRGB),
                          let selected = paper.blended(withFraction: selection.alphaComponent,
                                                       of: selection.withAlphaComponent(1))?.usingColorSpace(.sRGB)
                    else { return XCTFail("Unresolved selection") }
                    let selectedMatch = PanelPresentation.matchColor(accent: colors.accent, ink: colors.ink, selected: true)
                    for (text, surface) in [(selectedMatch, selected), (colors.ink, paper), (colors.secondary, paper),
                                            (colors.accent, paper), (colors.ink, selected)] {
                        guard let ink = text.usingColorSpace(.sRGB) else { return XCTFail("Unresolved ink") }
                        let a = luminance(ink), b = luminance(surface)
                        XCTAssertGreaterThanOrEqual((max(a, b) + 0.05) / (min(a, b) + 0.05), 4.5,
                                                    "\(theme) in \(name)")
                    }
                }
            }
        }
    }

    func testBookSpineAndSelectionInBothAppearances() throws {
        let book = PanelPalette.palette(for: .bookSpine)
        for name in [NSAppearance.Name.aqua, .darkAqua] {
            let appearance = try XCTUnwrap(NSAppearance(named: name))
            appearance.performAsCurrentDrawingAppearance {
                guard let paper = book.paper.usingColorSpace(.sRGB),
                      let accent = book.accent.usingColorSpace(.sRGB),
                      let selection = book.selection.usingColorSpace(.sRGB) else {
                    return XCTFail("Panel colors must resolve in sRGB")
                }
                XCTAssertEqual(paper.redComponent, name == .aqua ? 0.98 : 0.15, accuracy: 0.01)
                XCTAssertEqual(accent.redComponent, name == .aqua ? 0.53 : 0.95, accuracy: 0.01)
                XCTAssertEqual(selection.redComponent, accent.redComponent, accuracy: 0.01)
                XCTAssertEqual(selection.alphaComponent, 0.19, accuracy: 0.01)
            }
        }
    }

    func testIdleAndEmptyPagesCollapse() {
        XCTAssertEqual(PanelPresentation.panelWidth, 608)
        XCTAssertEqual(PanelPresentation.contentHeight(phase: .idle, presentation: .empty), 68)
        XCTAssertEqual(PanelPresentation.contentHeight(phase: .results, presentation: .empty), 68)
        XCTAssertEqual(PanelPresentation.contentHeight(phase: .noMatch, presentation: .empty), 121 + PanelPresentation.modeBarHeight)
        XCTAssertEqual(PanelPresentation.contentHeight(phase: .databaseUnavailable, presentation: .empty), 177)
    }

    func testMissKeepsPreviousResultsHeightUntilCleared() {
        let page = LookupPresentation(query: "übersetzen", results: [
            result("übersetzen", ["translate", "ferry", "cross", "carry over"], lang: .german)
        ])
        let height = PanelPresentation.contentHeight(phase: .results, presentation: page)
        for count in 0...1 {
            XCTAssertEqual(PanelPresentation.contentHeight(phase: .noMatch, presentation: .empty,
                suggestionCount: count, previousResultsHeight: height), height)
        }
        XCTAssertEqual(PanelPresentation.contentHeight(phase: .idle, presentation: .empty,
            previousResultsHeight: height), PanelPresentation.searchBarHeight)
    }

    func testSuggestionsAddOnlyTheirRowsAndFooterToNoMatch() {
        let base = PanelPresentation.contentHeight(phase: .noMatch, presentation: .empty)
        for count in 1...3 {
            let height = PanelPresentation.contentHeight(phase: .noMatch, presentation: .empty,
                width: 240, suggestionCount: count)
            XCTAssertEqual(height, base + PanelPresentation.suggestionHeight(count: count)
                + PanelPresentation.dividerHeight + PanelPresentation.footerHeight)
            XCTAssertLessThan(height, PanelPresentation.maxPanelHeight)
            XCTAssertEqual(PanelPresentation.contentHeight(phase: .noMatch, presentation: .empty,
                width: 240, suggestionCount: count, missRowHeight: 76), height + 36)
        }
        XCTAssertEqual(PanelPresentation.contentHeight(phase: .idle, presentation: .empty, suggestionCount: 3), 68)
    }

    func testTranslationColumnsStayFixedWhileTypingAndDeleting() throws {
        let prefix = result("Übersetzung", ["translation", "transmission"], lang: .german)
        let verb = result("übersetzen", ["translate"], lang: .german)
        let exact = result("über", ["above", "over"], lang: .german)
        for width in [PanelPresentation.panelWidth, 340] {
            let reference = PanelPresentation.layout(
                LookupPresentation(query: "übers", results: [prefix, verb]), width: width)
            let column = try XCTUnwrap(reference.targets.first)
            let source = try XCTUnwrap(reference.headwords.first)
            for query in ["über", "übers", "übersetzen", "übers", "über"] {
                let results = query == "über" ? [exact, prefix] : query == "übers" ? [prefix, verb] : [verb]
                let layout = PanelPresentation.layout(LookupPresentation(query: query, results: results), width: width)
                XCTAssertEqual(layout.headwords.count, results.count)
                XCTAssertEqual(layout.labels.first?.text, query == "übers" ? "Matches" : "Exact match")
                XCTAssertEqual(layout.targets.first?.frame, column.frame, query)
                XCTAssertEqual(layout.targets.first?.textFrame, column.textFrame, query)
                XCTAssertEqual(layout.targets.first?.frame.minY, layout.headwords.first?.frame.minY)
                for word in layout.headwords {
                    XCTAssertEqual(word.size, 16)
                    XCTAssertEqual(word.weight, .medium)
                    XCTAssertEqual(word.textFrame.minX, source.textFrame.minX)
                }
                for item in layout.targets {
                    XCTAssertEqual(item.size, 17)
                    XCTAssertEqual(item.weight, .regular)
                    XCTAssertEqual(item.frame.minX, column.frame.minX, query)
                    XCTAssertEqual(item.textFrame.minX, column.textFrame.minX, query)
                    XCTAssertEqual(item.frame.maxX, column.frame.maxX, query)
                }
            }
        }
    }

    func testEveryTranslationHasNonoverlappingMeasuredAnchor() {
        let page = LookupPresentation(query: "maintenance", results: [
            result("maintenance", ["Instandhaltung", "Wartung", "Unterhalt"]),
            result("maintenance costs", ["Wartungskosten", "Unterhaltskosten"])
        ])
        let layout = PanelPresentation.layout(page, width: PanelPresentation.panelWidth)
        XCTAssertEqual(layout.targets.map(\.target.id), page.selectableTargets.map(\.id))
        XCTAssertEqual(layout.headwords.map(\.target), page.headwords)
        for word in layout.headwords {
            XCTAssertTrue(word.frame.contains(word.textFrame))
            XCTAssertFalse(layout.targets.contains { $0.frame.intersects(word.frame) })
            XCTAssertFalse(layout.labels.contains { $0.frame.intersects(word.frame) })
        }
        for (index, item) in layout.targets.enumerated() {
            XCTAssertTrue(item.frame.contains(item.textFrame))
            XCTAssertEqual(item.textFrame.width, item.frame.width - 24)
            XCTAssertLessThanOrEqual(item.frame.maxY, layout.height)
            if index > 0 { XCTAssertGreaterThanOrEqual(item.frame.minY, layout.targets[index - 1].frame.maxY) }
        }
        XCTAssertTrue(layout.targets.allSatisfy { $0.size == 17 })
    }

    func testLongTranslationsAndHeadwordsGrowWithoutLineLimit() throws {
        let long = String(repeating: "Donaudampfschifffahrt ", count: 40)
        let page = LookupPresentation(query: "word", results: [result("word", [long]), result(long, [long])])
        let wide = PanelPresentation.layout(page, width: PanelPresentation.panelWidth)
        let narrow = PanelPresentation.layout(page, width: 400)
        XCTAssertGreaterThan(wide.targets[0].textFrame.height, 100)
        XCTAssertGreaterThan(narrow.height, wide.height)
        XCTAssertGreaterThan(narrow.targets[0].textFrame.height, wide.targets[0].textFrame.height)
        let longSource = wide.headwords.first { $0.target.text == long }
        XCTAssertGreaterThan(try XCTUnwrap(longSource).frame.height, 100)
        XCTAssertEqual(PanelPresentation.contentHeight(phase: .results, presentation: page), PanelPresentation.maxPanelHeight)
    }

    func testRelatedColumnSelectionAndFirstLineAlignment() throws {
        let page = LookupPresentation(query: "mainten", results: [
            result("maintenance", ["Instandhaltung", "Wartung", "Unterhalt"]),
            result("health maintenance organization", ["Krankenkasse", "Krankenkassa"]),
            result("low maintenance", ["wartungsarm"])
        ])
        for width in [PanelPresentation.panelWidth, 340] {
            let layout = PanelPresentation.layout(page, width: width)
            for word in layout.headwords {
                let first = try XCTUnwrap(layout.targets.first { $0.target.id.resultID == word.target.id.resultID })
                XCTAssertEqual(word.size, 16)
                XCTAssertEqual(first.size, 17)
                XCTAssertEqual(word.frame.minY, first.frame.minY)
                XCTAssertEqual(word.textFrame.minY, first.textFrame.minY)
                XCTAssertLessThan(word.frame.maxX, first.frame.minX)
                if width == PanelPresentation.panelWidth {
                    XCTAssertEqual(first.frame.height, 40)
                    if word.target.text == "health maintenance organization" {
                        // The medium-weight headword wraps while its translation fits.
                        XCTAssertGreaterThan(word.frame.height, first.frame.height)
                        XCTAssertLessThanOrEqual(word.frame.maxY, layout.headwords[2].frame.minY)
                    } else {
                        XCTAssertEqual(word.frame.height, first.frame.height)
                    }
                }
            }
        }
    }

    func testRelatedColumnsAlignAndMixedDirectionsAreLabeled() {
        let page = LookupPresentation(query: "no exact", results: [
            result("short", ["kurz"]), result("a considerably longer phrase", ["eine Phrase"], lang: .german)
        ])
        let layout = PanelPresentation.layout(page, width: PanelPresentation.panelWidth)
        XCTAssertEqual(layout.targets[0].frame.minX, layout.targets[1].frame.minX)
        XCTAssertTrue(layout.labels.contains { $0.text == "Matches" })
        XCTAssertFalse(layout.labels.contains { $0.text == "Exact match" })
        XCTAssertTrue(layout.labels.contains { $0.text == "English → German" })
        XCTAssertTrue(layout.labels.contains { $0.text == "German → English" })
    }

    func testFallbackRemainsMeasurableAndShortPageHeightIncludesFooter() {
        let page = LookupPresentation(query: "word", results: [result("word", [])])
        let layout = PanelPresentation.layout(page, width: PanelPresentation.panelWidth)
        XCTAssertEqual(layout.targets.count, 1)
        XCTAssertTrue(layout.targets[0].target.isHeadwordFallback)
        XCTAssertEqual(PanelPresentation.contentHeight(phase: .results, presentation: page),
                       68 + 1 + PanelPresentation.modeBarHeight + layout.height + 1 + PanelPresentation.footerHeight)
    }

    func testManyTargetsCapPanelButRemainInScrollableDocument() {
        let page = LookupPresentation(query: "word", results: (0..<50).map { result("word \($0)", ["one", "two", "three"]) })
        let layout = PanelPresentation.layout(page, width: PanelPresentation.panelWidth)
        XCTAssertEqual(layout.targets.count, 150)
        XCTAssertGreaterThan(layout.height, PanelPresentation.maxPanelHeight)
        XCTAssertEqual(PanelPresentation.contentHeight(phase: .results, presentation: page), 640)
        XCTAssertLessThan(layout.targets.last!.frame.maxY, layout.height)
    }

    private func infoPage(generation: UInt64 = 1) -> LookupPresentation {
        var page = LookupPresentation(query: "Bank", results: [
            result("Bank", ["bench"], lang: .german), result("bank", ["Ufer"])
        ], generation: generation)
        let german = WordInfo(key: page.exactKeys[0], groups: [
            .init(id: 1, gloss: nil, terms: [
                .init(id: 1, text: "Parkbank", tag: "österr.", relation: .synonym),
                .init(id: 2, text: "Sitzbank", tag: nil, relation: .synonym)
            ]),
            .init(id: 2, gloss: nil, terms: [
                .init(id: 1, text: String(repeating: "Finanzinstitut", count: 15),
                      tag: String(repeating: "regional ", count: 8), relation: .synonym)
            ])
        ], origins: [
            .init(id: 1, text: String(repeating: "Perhaps an early loan. ", count: 90), sourceTitle: "Bank #1?"),
            .init(id: 2, text: "Unknown.", sourceTitle: "Bank #1?")
        ])
        let english = WordInfo(key: page.exactKeys[1], groups: [
            .init(id: 1, gloss: "A sloping edge", terms: [
                .init(id: 1, text: "slope", tag: nil, relation: .similar),
                .init(id: 2, text: "opposite", tag: nil, relation: .opposite)
            ])
        ], origins: [.init(id: 1, text: "Uncertain.", sourceTitle: "bank")])
        page.setWordInfo([english, german])
        return page
    }

    func testFirstTranslationStaysAtSameHeightAcrossMixedPartialAndExactMatches() throws {
        let noun = result("Übersetzung", ["translation"], lang: .german)
        let pages = [
            LookupPresentation(query: "üb", results: [noun, result("uber", ["über"])]),
            LookupPresentation(query: "über", results: [result("über", ["above"], lang: .german)]),
            LookupPresentation(query: "übers", results: [noun])
        ]
        for width in [PanelPresentation.panelWidth, 340] {
            let tops = try pages.map { page in
                try XCTUnwrap(PanelPresentation.layout(page, width: width).targets.first).frame.minY
            }
            XCTAssertEqual(tops[0], tops[1])
            XCTAssertEqual(tops[1], tops[2])
        }
    }

    func testModeBarCountedOnceAndTargetlessOriginsKeepFooter() {
        var page = LookupPresentation(query: "Bank", results: [result("Bank", ["bench"], lang: .german)])
        let before = PanelPresentation.contentHeight(phase: .results, presentation: page)
        page.setWordInfo([WordInfo(key: page.exactKeys[0], groups: [], origins: [
            .init(id: 1, text: "Unknown.", sourceTitle: "Bank")
        ])])
        XCTAssertEqual(PanelPresentation.contentHeight(phase: .results, presentation: page),
                       before)
        page.selectMode(.origins)
        let layout = PanelPresentation.layout(page, width: PanelPresentation.panelWidth)
        XCTAssertTrue(layout.targets.isEmpty)
        XCTAssertEqual(PanelPresentation.contentHeight(phase: .results, presentation: page, footerHeight: 60),
                       68 + 2 + PanelPresentation.modeBarHeight + layout.height + 60)
    }

    func testTermFlowWrapsAndPreservesOrderedTargetsAndLabels() throws {
        var page = infoPage()
        page.selectMode(.synonyms)
        let wide = PanelPresentation.layout(page, width: PanelPresentation.panelWidth)
        let narrow = PanelPresentation.layout(page, width: 200)
        XCTAssertEqual(wide.targets[0].frame.minY, wide.targets[1].frame.minY)
        XCTAssertGreaterThan(narrow.targets[1].frame.minY, narrow.targets[0].frame.minY)
        XCTAssertGreaterThan(narrow.height, wide.height)
        XCTAssertEqual(narrow.labels.map(\.text), [
            "Synonyms of Bank · German", "Synonyms of bank · English", "A sloping edge", "Similar", "Opposites"
        ])
        XCTAssertEqual(narrow.dividers.count, 2)
        XCTAssertEqual(narrow.targets.map(\.target), page.selectableTargets)
        XCTAssertGreaterThan(try XCTUnwrap(narrow.targets[2].tag).frame.height, 30)
        for (index, item) in narrow.targets.enumerated() {
            XCTAssertTrue(item.frame.contains(item.textFrame))
            if let tag = item.tag { XCTAssertTrue(item.frame.contains(tag.frame)) }
            XCTAssertLessThanOrEqual(item.frame.maxX, 200)
            XCTAssertLessThanOrEqual(item.frame.maxY, narrow.height)
            XCTAssertFalse(narrow.targets.prefix(index).contains { $0.frame.intersects(item.frame) })
            XCTAssertFalse(narrow.labels.contains { $0.frame.intersects(item.frame) })
        }
    }

    func testLongOriginsKeepNumbersProseAndSourceAttribution() {
        var page = infoPage()
        page.selectMode(.origins)
        let narrow = PanelPresentation.layout(page, width: 240)
        XCTAssertGreaterThan(narrow.height, PanelPresentation.layout(page, width: PanelPresentation.panelWidth).height)
        XCTAssertEqual(PanelPresentation.contentHeight(phase: .results, presentation: page, width: 240), 640)
        XCTAssertEqual(narrow.labels.map(\.text), [
            "Origin of Bank · German", "1", page.originSections[0].origins[0].text, "2", "Unknown.",
            "Wiktionary · CC BY-SA 4.0", "https://en.wiktionary.org/wiki/Bank_%231%3F",
            "Origin of bank · English", "1", "Uncertain.", "Wiktionary · CC BY-SA 4.0",
            "https://en.wiktionary.org/wiki/bank"
        ])
        for label in narrow.labels {
            XCTAssertLessThanOrEqual(label.frame.maxX, 240)
            XCTAssertLessThanOrEqual(label.frame.maxY, narrow.height)
        }
    }

    func testNativeHitsIncludeTagAndTargetlessPagesResetScrolling() throws {
        var page = infoPage()
        page.selectMode(.synonyms)
        let scroll = ResultScrollView.make()
        scroll.frame = CGRect(x: 0, y: 0, width: 240, height: 140)
        var clicked: LookupPresentation.TargetID?
        scroll.render(page, selected: nil, width: 240) { clicked = $0 }
        scroll.layoutSubtreeIfNeeded()
        let document = try XCTUnwrap(scroll.documentView)
        let item = try XCTUnwrap(PanelPresentation.layout(page, width: 240).targets.first)
        let tag = try XCTUnwrap(item.tag)
        let button = try XCTUnwrap(document.hitTest(CGPoint(x: tag.frame.midX, y: tag.frame.midY)) as? NSButton)
        XCTAssertFalse(button.acceptsFirstResponder)
        XCTAssertEqual(button.frame, item.frame)
        button.performClick(nil)
        XCTAssertEqual(clicked, item.target.id)
        scroll.render(page, selected: page.selectableTargets.last?.id, width: 240) { _ in }
        scroll.layoutSubtreeIfNeeded()
        XCTAssertGreaterThan(scroll.contentView.bounds.minY, 0)
        scroll.render(page, selected: item.target.id, width: 240) { _ in }
        page.selectMode(.origins)
        scroll.render(page, selected: nil, width: 240) { _ in }
        scroll.layoutSubtreeIfNeeded()
        XCTAssertNil(scroll.pendingReveal)
        XCTAssertEqual(scroll.contentView.bounds.minY, 0)
        XCTAssertFalse(document.subviews.contains { $0 is NSButton })
        scroll.contentView.scroll(to: CGPoint(x: 0, y: 200))
        XCTAssertGreaterThan(scroll.contentView.bounds.minY, 0)
        var next = infoPage(generation: 2)
        next.selectMode(.origins)
        scroll.render(next, selected: nil, width: 240) { _ in }
        XCTAssertEqual(scroll.contentView.bounds.minY, 0)
    }
}
