import CoreText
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
        scroll.render(viewModel, width: width)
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
    private var rows: [PanelPresentation.TargetFrame] = []
    private weak var restorationSource: LookupViewModel?

    func render(_ model: LookupViewModel, width: CGFloat) {
        model.captureAnchor = { [weak self] page in self?.anchor(for: page) }
        render(model.presentation, selected: model.selectedTargetID, width: width) { id in
            model.selectTarget(id)
        }
        restorationSource = model
        needsLayout = true
    }

    private func anchor(for source: LookupPresentation) -> LookupHistory.Anchor? {
        // A heading or gap at the top produces a negative offset to the next row.
        let top = contentView.bounds.minY
        guard source.generation == page.generation, source.mode == page.mode,
              let row = rows.first(where: { $0.frame.maxY > top }),
              let location = LookupHistory.Location.capture(row.target.id, in: source) else { return nil }
        return .init(location: location, offset: top - row.frame.minY)
    }

    func render(_ presentation: LookupPresentation, selected: LookupPresentation.TargetID?,
                width: CGFloat, onSelect: @escaping (LookupPresentation.TargetID) -> Void) {
        let geometry = PanelPresentation.layout(presentation, width: width)
        guard let document = documentView as? ResultDocument else { return }
        // Resizing the document can trigger layout before the new rows are ready.
        restorationSource = nil
        // Include originals that extend below their translations. Prefer the
        // translation when both columns start on the same line.
        rows = (geometry.targets + geometry.headwords).sorted { $0.frame.minY < $1.frame.minY }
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
            let select = ResultAction(item: item, selected: active, isTranslationRow: presentation.mode == .translations)
            select.state = active ? .on : .off
            let description = item.accessibleText
            select.title = item.target.id.isHeadword ? "Select original \(description)" : "Select \(description)"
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
        guard contentView.bounds.height > 0, let documentView else { return }
        if let source = restorationSource {
            restorationSource = nil
            if let anchor = source.takeRestoration(for: page),
               let id = anchor.location.resolve(in: page),
               let row = rows.first(where: { $0.target.id == id }) {
                pendingReveal = nil
                let bottom = documentView.bounds.height - contentView.bounds.height
                // A wider panel can unwrap the saved line completely.
                let offset = anchor.offset < row.frame.height ? anchor.offset : 0
                let y = max(0, min(row.frame.minY + offset, bottom))
                contentView.scroll(to: CGPoint(x: 0, y: y))
                reflectScrolledClipView(contentView)
                return
            }
        }
        if let rect = pendingReveal {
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
            attributes: PanelPresentation.attributes(size: size, weight: bold ? .semibold : .regular,
                color: primary ? PanelPalette.ink : PanelPalette.secondary, prose: prose))
    }
}
private final class ResultAction: NSButton {
    let item: PanelPresentation.TargetFrame
    let selected: Bool
    let isTranslationRow: Bool
    var onClick: (() -> Void)?
    override var acceptsFirstResponder: Bool { false }
    override var isFlipped: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    init(item: PanelPresentation.TargetFrame, selected: Bool, isTranslationRow: Bool) {
        self.item = item
        self.selected = selected
        self.isTranslationRow = isTranslationRow
        super.init(frame: item.frame)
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
        let textFrame = item.textFrame.offsetBy(dx: -frame.minX, dy: -frame.minY)
        let text = item.attributedText(selected: selected)
        if !drawSingleLine(text, in: textFrame) {
            text.draw(with: textFrame, options: [.usesLineFragmentOrigin, .usesFontLeading])
        }
        if let bookmark = item.bookmarkFrame {
            let rect = bookmark.offsetBy(dx: -frame.minX, dy: -frame.minY)
            let path = NSBezierPath()
            path.move(to: CGPoint(x: rect.minX, y: rect.minY))
            path.line(to: CGPoint(x: rect.maxX, y: rect.minY))
            path.line(to: CGPoint(x: rect.maxX, y: rect.maxY))
            path.line(to: CGPoint(x: rect.midX, y: rect.maxY - 3))
            path.line(to: CGPoint(x: rect.minX, y: rect.maxY))
            path.close()
            PanelPresentation.matchColor(accent: PanelPalette.accent, ink: PanelPalette.ink, selected: selected).setFill()
            path.fill()
        }
        for label in [item.leadingLabel, item.tag].compactMap({ $0 }) {
            let rect = label.frame.offsetBy(dx: -frame.minX, dy: -frame.minY)
            (label.text as NSString).draw(with: rect, options: [.usesLineFragmentOrigin, .usesFontLeading],
                attributes: PanelPresentation.attributes(size: label.size, color: selected ? PanelPalette.ink : PanelPalette.secondary))
        }
    }

    // Center the visible glyphs; ascenders and descenders differ between words.
    private func drawSingleLine(_ text: NSAttributedString, in rect: CGRect) -> Bool {
        guard isTranslationRow, !text.string.contains(where: { $0.isNewline }),
              let context = NSGraphicsContext.current?.cgContext else { return false }
        let line = CTLineCreateWithAttributedString(text)
        let ink = CTLineGetBoundsWithOptions(line, .useGlyphPathBounds)
        guard !ink.isEmpty, CTLineGetTypographicBounds(line, nil, nil, nil) <= rect.width else { return false }
        context.saveGState()
        context.translateBy(x: rect.minX, y: rect.midY)
        context.scaleBy(x: 1, y: -1)
        context.textMatrix = .identity
        context.textPosition = CGPoint(x: 0, y: -ink.midY)
        CTLineDraw(line, context)
        context.restoreGState()
        return true
    }
}
