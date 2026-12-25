import AppKit
import SwiftUI

/// Leave the editor first responder, including after a mouse or accessibility action.
private final class NavigationButton: NSButton {
    var invoke: (() -> Void)?
    override var acceptsFirstResponder: Bool { false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override init(frame: NSRect) {
        super.init(frame: frame)
        target = self
        action = #selector(activate)
        isBordered = false
        setButtonType(.momentaryChange)
        contentTintColor = PanelPalette.accent
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    @objc private func activate() { invoke?() }
}

struct BackButton: NSViewRepresentable {
    let model: LookupViewModel
    static let side: CGFloat = 24

    func makeNSView(context: Context) -> NSButton {
        let button = NavigationButton()
        button.image = NSImage(systemSymbolName: "chevron.left", accessibilityDescription: "Back")
        button.imagePosition = .imageOnly
        button.toolTip = "Back (Command-Left Bracket, or Command-Option-5 on German keyboards)"
        button.setAccessibilityLabel("Back")
        return button
    }

    func updateNSView(_ button: NSButton, context: Context) {
        button.isEnabled = model.canGoBack
        (button as? NavigationButton)?.invoke = { model.goBack() }
    }
}

struct RecentLookups: NSViewRepresentable {
    let model: LookupViewModel

    static func panelHeight(count: Int) -> CGFloat {
        guard count > 0 else { return PanelPresentation.searchBarHeight }
        return PanelPresentation.searchBarHeight + PanelPresentation.dividerHeight
            + RecentListView.headerHeight + CGFloat(min(count, 6)) * PanelPresentation.suggestionRowHeight
            + PanelPresentation.listVerticalPadding
    }

    func makeNSView(context: Context) -> RecentListView { RecentListView() }
    func updateNSView(_ view: RecentListView, context: Context) {
        view.update(model: model)
    }
}

/// Keep Clear Recents reachable even when the panel is clamped by the screen.
final class RecentListView: NSView {
    static let headerHeight: CGFloat = 36
    private let title = NSTextField(labelWithString: "Recent searches")
    private let clear = NavigationButton()
    private let scroll = NSScrollView()
    private final class Document: NSView {
        override var isFlipped: Bool { true }
    }
    private let document = Document()
    private var rows: [NavigationButton] = []
    private var reveal: NavigationButton?
    override var isFlipped: Bool { true }

    override init(frame: NSRect) {
        super.init(frame: frame)
        title.font = .systemFont(ofSize: 12, weight: .semibold)
        title.textColor = PanelPalette.secondary
        clear.title = "Clear Recents"
        clear.font = .systemFont(ofSize: 13)
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = true
        scroll.scrollerStyle = .overlay
        scroll.autohidesScrollers = true
        scroll.documentView = document
        addSubview(title)
        addSubview(clear)
        addSubview(scroll)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func update(model: LookupViewModel) {
        clear.invoke = {
            if model.selectedRecent != nil { model.clearRecents() }
        }
        let words = model.recents
        if rows.map(\.title) != words {
            rows.forEach { $0.removeFromSuperview() }
            rows = words.map { word in
                let button = NavigationButton()
                button.title = word
                button.font = .systemFont(ofSize: 15)
                button.alignment = .left
                button.lineBreakMode = .byTruncatingTail
                button.contentTintColor = PanelPalette.ink
                button.wantsLayer = true
                button.layer?.cornerRadius = 7
                button.setAccessibilityLabel("Look up \(word)")
                button.toolTip = word
                document.addSubview(button)
                return button
            }
        }
        reveal = nil
        for button in rows {
            let word = button.title
            button.invoke = { model.recall(word) }
            let selected = word == model.selectedRecent
            button.layer?.backgroundColor = selected ? PanelPalette.selection.cgColor : nil
            button.setAccessibilityValue(selected ? "Selected" : "Not selected")
            if selected { reveal = button }
        }
        needsLayout = true
    }

    override func layout() {
        super.layout()
        let width = bounds.width
        let header = Self.headerHeight
        title.frame = CGRect(x: 24, y: 9, width: max(1, width - 176), height: 20)
        clear.frame = CGRect(x: width - 135, y: 6, width: 118, height: 24)
        scroll.frame = CGRect(x: 0, y: header, width: width,
            height: max(0, bounds.height - header - PanelPresentation.listVerticalPadding))
        let height = PanelPresentation.suggestionRowHeight
        document.frame.size = CGSize(width: width, height: CGFloat(rows.count) * height)
        for (index, button) in rows.enumerated() {
            button.frame = CGRect(x: 20, y: CGFloat(index) * height, width: max(1, width - 40), height: height)
        }
        if let reveal, scroll.bounds.height > 0 {
            document.scrollToVisible(reveal.frame)
            self.reveal = nil
        }
    }
}
