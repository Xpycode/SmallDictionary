import AppKit
import SwiftUI

/// Explicit lookup actions; native buttons keep the search editor focused.
struct SuggestionList: NSViewRepresentable {
    let viewModel: LookupViewModel
    let width: CGFloat

    func makeNSView(context: Context) -> NSScrollView {
        let scroll = NSScrollView()
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = true
        scroll.scrollerStyle = .overlay
        scroll.autohidesScrollers = true
        scroll.documentView = SuggestionDocument()
        return scroll
    }

    func updateNSView(_ scroll: NSScrollView, context: Context) {
        guard let document = scroll.documentView else { return }
        let suggestions = viewModel.displayedSuggestions
        let generation = viewModel.presentation.generation
        let selected = viewModel.selectedSuggestionID
        document.subviews.forEach { $0.removeFromSuperview() }
        document.frame = CGRect(x: 0, y: 0, width: width,
                                height: PanelPresentation.suggestionHeight(count: suggestions.count))
        let heading = NSTextField(labelWithString: "Did you mean?")
        heading.font = .systemFont(ofSize: 12, weight: .semibold)
        heading.textColor = PanelPalette.secondary
        heading.frame = CGRect(x: 24, y: 3, width: max(1, width - 48), height: 22)
        document.addSubview(heading)
        for (index, suggestion) in suggestions.enumerated() {
            let button = SuggestionAction(frame: CGRect(x: 16,
                y: PanelPresentation.suggestionHeadingHeight + CGFloat(index) * PanelPresentation.suggestionRowHeight,
                width: max(1, width - 32), height: PanelPresentation.suggestionRowHeight))
            button.isEnabled = generation == viewModel.suggestionGeneration
            button.title = "Look up \(suggestion.headword)"
            button.toolTip = button.title
            button.setAccessibilityLabel(button.title)
            button.selected = selected == suggestion.id
            button.setAccessibilityValue(button.selected ? "Selected" : "Not selected")
            button.onActivate = { viewModel.activateSuggestion(suggestion.id, generation: generation) }
            document.addSubview(button)
            if button.selected { document.scrollToVisible(button.frame) }
        }
    }
}

private final class SuggestionDocument: NSView {
    override var isFlipped: Bool { true }
}

private final class SuggestionAction: NSButton {
    var selected = false
    var onActivate: (() -> Void)?
    override var acceptsFirstResponder: Bool { false }
    override var isFlipped: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override init(frame: NSRect) {
        super.init(frame: frame)
        isBordered = false
        setButtonType(.momentaryChange)
        target = self
        action = #selector(activate)
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    @objc private func activate() { onActivate?() }
    override func draw(_ dirtyRect: NSRect) {
        if selected {
            PanelPalette.selection.setFill()
            NSBezierPath(roundedRect: bounds, xRadius: 8, yRadius: 8).fill()
        }
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineBreakMode = .byTruncatingTail
        let text = NSAttributedString(string: title, attributes: [
            .font: NSFont.systemFont(ofSize: 14), .foregroundColor: PanelPalette.ink,
            .paragraphStyle: paragraph
        ])
        let textHeight = ceil(text.size().height)
        let textFrame = CGRect(x: 12, y: (bounds.height - textHeight) / 2,
                               width: max(1, bounds.width - 24), height: textHeight)
        // Line-fragment drawing treats the rectangle as a top-origin text box.
        // Without it, NSString positions the baseline at the rectangle origin.
        text.draw(with: textFrame, options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine])
    }
}
