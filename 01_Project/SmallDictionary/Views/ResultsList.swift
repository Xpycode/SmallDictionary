import SwiftUI
import AppKit

/// Native controls deliberately refuse first responder: clicking a result
/// selects it while the search editor stays ready for the next keystroke.
struct ResultsList: NSViewRepresentable {
    let viewModel: LookupViewModel
    let width: CGFloat

    func makeNSView(context: Context) -> ResultScrollView {
        ResultScrollView.make()
    }

    func updateNSView(_ scroll: ResultScrollView, context: Context) {
        scroll.render(viewModel.presentation, selected: viewModel.selectedTargetID, width: width) { id in
            viewModel.selectTarget(id)
        }
    }
}

final class ResultScrollView: NSScrollView {
    override var acceptsFirstResponder: Bool { false }
    static func make() -> ResultScrollView {
        let scroll = ResultScrollView()
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = true
        scroll.scrollerStyle = .overlay
        scroll.autohidesScrollers = true
        scroll.documentView = ResultDocument()
        return scroll
    }

    var selection: LookupPresentation.TargetID?
    var page: LookupPresentation = .empty
    var layoutWidth: CGFloat = 0
    var pendingReveal: CGRect?

    func render(_ presentation: LookupPresentation, selected: LookupPresentation.TargetID?,
                width: CGFloat, onSelect: @escaping (LookupPresentation.TargetID) -> Void) {
        let geometry = PanelPresentation.layout(presentation, width: width)
        guard let document = documentView as? ResultDocument else { return }
        let pageChanged = page.generation != presentation.generation || page.mode != presentation.mode
        let shouldReveal = selection != selected || pageChanged || layoutWidth != width
        selection = selected
        page = presentation
        layoutWidth = width
        document.subviews.forEach { $0.removeFromSuperview() }
        document.frame = CGRect(x: 0, y: 0, width: width, height: geometry.height)
        for label in geometry.labels {
            let view = ResultLabel(frame: label.frame)
            view.text = label.text
            view.size = label.size
            view.bold = label.bold
            view.primary = label.primary
            view.prose = label.prose
            view.setAccessibilityElement(true)
            view.setAccessibilityRole(.staticText)
            view.setAccessibilityLabel(label.text)
            document.addSubview(view)
        }
        for rect in geometry.dividers {
            let line = NSBox(frame: rect)
            line.boxType = .separator
            document.addSubview(line)
        }
        let actions = geometry.headwords + geometry.targets
        for item in actions {
            let active = item.target.id == selected
            let select = ResultAction(frame: item.frame)
            select.selected = active
            select.textFrame = item.textFrame.offsetBy(dx: -item.frame.minX, dy: -item.frame.minY)
            select.tagLabel = item.tag
            select.text = item.target.displayText
            select.size = item.size
            select.isHeadword = item.target.id.isHeadword
            select.state = active ? .on : .off
            let description = select.text + (item.tag.map { ", " + $0.text } ?? "")
            select.title = select.isHeadword ? "Select original \(description)" : "Select \(description)"
            select.setAccessibilityLabel(select.title)
            select.setAccessibilityValue(active ? "Selected" : "Not selected")
            select.toolTip = description
            select.onClick = { onSelect(item.target.id) }
            document.addSubview(select)
        }
        if pageChanged {
            pendingReveal = nil
            contentView.scroll(to: .zero)
            reflectScrolledClipView(contentView)
        }
        if shouldReveal, let item = actions.first(where: { $0.target.id == selected }) {
            // Repeat after viewport layout: the height relay may resize the panel
            // in the same update as a new accepted page or a width change.
            pendingReveal = item.frame.insetBy(dx: 0, dy: -4)
            needsLayout = true
        }
    }

    override func layout() {
        super.layout()
        if let rect = pendingReveal, let documentView {
            pendingReveal = nil
            documentView.scrollToVisible(rect)
        }
    }
}
private final class ResultDocument: NSView {
    override var isFlipped: Bool { true }
}
private final class ResultLabel: NSView {
    var text = ""
    var size: CGFloat = 14
    var bold = false
    var primary = false
    var prose = false
    override var isFlipped: Bool { true }
    override func draw(_ dirtyRect: NSRect) {
        (text as NSString).draw(with: bounds, options: [.usesLineFragmentOrigin, .usesFontLeading],
            attributes: PanelPresentation.attributes(size: size, bold: bold,
                color: primary ? PanelPalette.ink : PanelPalette.secondary, prose: prose))
    }
}
private final class ResultAction: NSButton {
    var text = ""
    var size: CGFloat = 15
    var selected = false
    var isHeadword = false
    var textFrame = CGRect.zero
    var tagLabel: PanelPresentation.Label?
    var onClick: (() -> Void)?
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
    @objc private func activate() { onClick?() }
    override func draw(_ dirtyRect: NSRect) {
        if selected {
            PanelPalette.selection.setFill()
            NSBezierPath(roundedRect: bounds, xRadius: 8, yRadius: 8).fill()
        }
        (text as NSString).draw(with: textFrame, options: [.usesLineFragmentOrigin, .usesFontLeading],
            attributes: PanelPresentation.attributes(size: size, bold: isHeadword && size == 18,
                color: isHeadword && size == 15 && !selected ? PanelPalette.secondary : PanelPalette.ink))
        if let tagLabel {
            let rect = tagLabel.frame.offsetBy(dx: -frame.minX, dy: -frame.minY)
            (tagLabel.text as NSString).draw(with: rect, options: [.usesLineFragmentOrigin, .usesFontLeading],
                attributes: PanelPresentation.attributes(size: tagLabel.size, color: PanelPalette.secondary))
        }
    }
}
