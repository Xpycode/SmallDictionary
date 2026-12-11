import SwiftUI
import AppKit

/// Native controls deliberately refuse first responder: clicking a translation
/// selects it while the search editor stays ready for the next keystroke.
struct ResultsList: NSViewRepresentable {
    let viewModel: LookupViewModel
    let width: CGFloat

    func makeNSView(context: Context) -> ResultScrollView {
        let scroll = ResultScrollView()
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = true
        scroll.scrollerStyle = .overlay
        scroll.autohidesScrollers = true
        scroll.documentView = ResultDocument()
        return scroll
    }

    func updateNSView(_ scroll: ResultScrollView, context: Context) {
        // Reading observable state here registers updates for selection and feedback.
        let selected = viewModel.selectedTargetID
        let copied = viewModel.lastCopied
        let presentation = viewModel.presentation
        let geometry = PanelPresentation.layout(presentation, width: width)
        guard let document = scroll.documentView as? ResultDocument else { return }
        let pageChanged = scroll.page != presentation
        let shouldReveal = scroll.selection != selected || pageChanged || scroll.layoutWidth != width
        scroll.selection = selected
        scroll.page = presentation
        scroll.layoutWidth = width
        document.subviews.forEach { $0.removeFromSuperview() }
        document.frame = CGRect(x: 0, y: 0, width: width, height: geometry.height)
        for label in geometry.labels {
            let view = ResultLabel(frame: label.frame)
            view.text = label.text
            view.size = label.size
            view.bold = label.bold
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
        for item in geometry.targets {
            let active = item.target.id == selected
            let confirmed = copied == LookupViewModel.CopyTarget(resultID: item.target.id.resultID, translationIndex: item.target.id.translationIndex)
            let background = ResultSelection(frame: item.frame)
            background.selected = active
            document.addSubview(background)
            let select = ResultAction(frame: item.textFrame)
            select.text = item.target.isHeadwordFallback ? "\(item.target.text) (headword; no translation)" : item.target.text
            select.size = item.size
            select.state = active ? .on : .off
            select.title = "Select \(select.text)"
            select.setAccessibilityLabel("Select \(select.text)")
            select.setAccessibilityValue(active ? "Selected" : "Not selected")
            select.toolTip = select.text
            select.onClick = { viewModel.selectTarget(item.target.id) }
            document.addSubview(select)
            let copy = ResultAction(frame: item.copyFrame)
            copy.text = confirmed ? "Copied" : "Copy"
            copy.size = 12
            copy.ink = .controlAccentColor
            copy.title = "\(confirmed ? "Copied" : "Copy") \(item.target.text)"
            copy.setAccessibilityLabel("\(confirmed ? "Copied" : "Copy") \(item.target.text)")
            copy.onClick = { viewModel.copyTarget(item.target.id) }
            document.addSubview(copy)
        }
        if pageChanged {
            scroll.contentView.scroll(to: .zero)
            scroll.reflectScrolledClipView(scroll.contentView)
        }
        if shouldReveal, let item = geometry.targets.first(where: { $0.target.id == selected }) {
            // Repeat after viewport layout: the height relay may resize the panel
            // in the same update as a new accepted page or a width change.
            scroll.pendingReveal = item.frame.insetBy(dx: 0, dy: -4)
            scroll.needsLayout = true
        }
    }
}

final class ResultScrollView: NSScrollView {
    var selection: LookupPresentation.TargetID?
    var page: LookupPresentation = .empty
    var layoutWidth: CGFloat = 0
    var pendingReveal: CGRect?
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
    override var isFlipped: Bool { true }
    override func draw(_ dirtyRect: NSRect) {
        (text as NSString).draw(with: bounds, options: [.usesLineFragmentOrigin, .usesFontLeading],
            attributes: PanelPresentation.attributes(size: size, bold: bold, color: size == 18 ? .labelColor : .secondaryLabelColor))
    }
}
private final class ResultSelection: NSView {
    var selected = false
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
    override func draw(_ dirtyRect: NSRect) {
        if selected {
            NSColor.controlAccentColor.withAlphaComponent(0.18).setFill()
            NSBezierPath(roundedRect: bounds, xRadius: 8, yRadius: 8).fill()
        }
    }
}
private final class ResultAction: NSButton {
    var text = ""
    var size: CGFloat = 15
    var ink: NSColor = .labelColor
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
        (text as NSString).draw(with: bounds, options: [.usesLineFragmentOrigin, .usesFontLeading],
            attributes: PanelPresentation.attributes(size: size, color: ink))
    }
}
