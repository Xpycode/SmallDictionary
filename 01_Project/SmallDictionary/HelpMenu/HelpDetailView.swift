// Adapted from appHELP's HighlightingTextView. All content stays in a
// read-only text view, including when there is no active search.
import AppKit
import SwiftUI

struct HelpDetailView: NSViewRepresentable {
    let topic: HelpTopic
    let query: String

    @MainActor
    final class Coordinator {
        var topic: HelpTopic?
        var query = ""
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> NSScrollView {
        let scroll = NSTextView.scrollableTextView()
        scroll.autohidesScrollers = true
        if let view = scroll.documentView as? NSTextView {
            view.isEditable = false
            view.isSelectable = true
            view.textContainerInset = NSSize(width: 20, height: 20)
            view.setAccessibilityLabel("Help article")
        }
        return scroll
    }

    func updateNSView(_ scroll: NSScrollView, context: Context) {
        let state = context.coordinator
        guard let view = scroll.documentView as? NSTextView,
              state.topic != topic || state.query != query else { return }
        state.topic = topic
        state.query = query

        let article = Self.articleText(topic.markdown)
        let text = article.string
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let matches = HelpViewModel.matchRanges(of: term, in: text)
        for match in matches {
            article.addAttribute(.backgroundColor, value: NSColor.systemYellow.withAlphaComponent(0.45),
                                 range: NSRange(match, in: text))
        }
        view.textStorage?.setAttributedString(article)
        if let first = matches.first {
            view.scrollRangeToVisible(NSRange(first, in: text))
        } else {
            view.scroll(.zero)
        }
    }

    // The bundled articles use just headings, paragraphs, bullets and bold.
    // No Markdown attachments, image providers or link handling.
    private static func articleText(_ markdown: String) -> NSMutableAttributedString {
        let result = NSMutableAttributedString(string: "")
        for raw in markdown.split(separator: "\n") {
            var line = String(raw)
            let style = NSMutableParagraphStyle()
            style.lineSpacing = 2
            style.paragraphSpacing = 10
            let font: NSFont
            if line.hasPrefix("# ") {
                line.removeFirst(2)
                font = .systemFont(ofSize: 23, weight: .bold)
            } else if line.hasPrefix("## ") {
                line.removeFirst(3)
                style.paragraphSpacingBefore = 8
                font = .systemFont(ofSize: 17, weight: .semibold)
            } else {
                font = .systemFont(ofSize: 14)
                if line.hasPrefix("- ") {
                    line = "•\t" + line.dropFirst(2)
                    style.headIndent = 18
                    style.tabStops = [NSTextTab(textAlignment: .left, location: 18, options: [:])]
                }
            }
            for (index, part) in (line + "\n").components(separatedBy: "**").enumerated() {
                let runFont = index.isMultiple(of: 2) ? font : NSFont.boldSystemFont(ofSize: font.pointSize)
                result.append(NSAttributedString(string: part, attributes: [
                    .font: runFont, .foregroundColor: NSColor.labelColor, .paragraphStyle: style,
                ]))
            }
        }
        return result
    }
}
