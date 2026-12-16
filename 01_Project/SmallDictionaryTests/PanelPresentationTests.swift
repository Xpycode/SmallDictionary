import AppKit
import XCTest
@testable import SmallDictionaryTestSupport

/// Geometry and offscreen native views; no windows, application launch, or system pasteboard.
@MainActor
final class PanelPresentationTests: XCTestCase {
    private func result(_ word: String, _ translations: [String], lang: DictionaryLanguage = .english) -> LookupResult {
        LookupResult(lang: lang, headword: word, translations: translations, maxScore: nil, relImportance: nil)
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
                    for (text, surface) in [(colors.ink, paper), (colors.secondary, paper),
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
        XCTAssertEqual(PanelPresentation.contentHeight(phase: .noMatch, presentation: .empty), 121)
        XCTAssertEqual(PanelPresentation.contentHeight(phase: .databaseUnavailable(reason: "test"), presentation: .empty), 177)
    }

    func testSuggestionsAddOnlyTheirRowsAndFooterToNoMatch() {
        let base = PanelPresentation.contentHeight(phase: .noMatch, presentation: .empty)
        for count in 1...3 {
            let height = PanelPresentation.contentHeight(phase: .noMatch, presentation: .empty,
                width: 240, suggestionCount: count)
            XCTAssertEqual(height, base + PanelPresentation.suggestionHeight(count: count)
                + PanelPresentation.dividerHeight + PanelPresentation.footerHeight)
            XCTAssertLessThan(height, PanelPresentation.maxPanelHeight)
        }
        XCTAssertEqual(PanelPresentation.contentHeight(phase: .idle, presentation: .empty, suggestionCount: 3), 68)
    }

    func testEveryTranslationHasNonoverlappingFullWidthMeasuredAnchor() {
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
        XCTAssertEqual(layout.targets.first?.size, 21)
        XCTAssertEqual(layout.targets.last?.size, 15)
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
                XCTAssertEqual(word.size, first.size)
                XCTAssertEqual(word.frame.minY, first.frame.minY)
                XCTAssertEqual(word.textFrame.minY, first.textFrame.minY)
                XCTAssertLessThan(word.frame.maxX, first.frame.minX)
                if width == PanelPresentation.panelWidth {
                    XCTAssertEqual(word.frame.height, first.frame.height)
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
        XCTAssertFalse(layout.labels.contains { $0.text == "EXACT MATCH" })
        XCTAssertTrue(layout.labels.contains { $0.text == "English → German" })
        XCTAssertTrue(layout.labels.contains { $0.text == "German → English" })
    }

    func testFallbackRemainsMeasurableAndShortPageHeightIncludesFooter() {
        let page = LookupPresentation(query: "word", results: [result("word", [])])
        let layout = PanelPresentation.layout(page, width: PanelPresentation.panelWidth)
        XCTAssertEqual(layout.targets.count, 1)
        XCTAssertTrue(layout.targets[0].target.isHeadwordFallback)
        XCTAssertEqual(PanelPresentation.contentHeight(phase: .results, presentation: page),
                       68 + 1 + layout.height + 1 + PanelPresentation.footerHeight)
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

    func testModeBarCountedOnceAndTargetlessOriginsKeepFooter() {
        var page = LookupPresentation(query: "Bank", results: [result("Bank", ["bench"], lang: .german)])
        let before = PanelPresentation.contentHeight(phase: .results, presentation: page)
        page.setWordInfo([WordInfo(key: page.exactKeys[0], groups: [], origins: [
            .init(id: 1, text: "Unknown.", sourceTitle: "Bank")
        ])])
        XCTAssertEqual(PanelPresentation.contentHeight(phase: .results, presentation: page),
                       before + PanelPresentation.modeBarHeight)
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
