import AppKit
import SwiftUI

struct ModeBar: View {
    let viewModel: LookupViewModel
    let width: CGFloat

    var body: some View {
        let page = viewModel.presentation
        HStack(spacing: width < 360 ? 4 : 14) {
            ForEach(LookupPresentation.Mode.allCases, id: \.self) { mode in
                ModeControl(mode: mode, selected: page.mode == mode, enabled: page.isEnabled(mode)) {
                    viewModel.selectMode(mode, generation: page.generation)
                }
                .overlay(alignment: .bottom) {
                    if page.mode == mode {
                        Rectangle().fill(Color(nsColor: PanelPalette.accent)).frame(height: 2)
                            .allowsHitTesting(false)
                    }
                }
            }
            Spacer(minLength: 0)
            if width >= 410 && page.canSwitchModes {
                Text("Tab to switch").font(.system(size: 11)).foregroundStyle(Color(nsColor: PanelPalette.secondary))
            }
        }
        .padding(.horizontal, width < 360 ? 8 : 20)
        .frame(height: PanelPresentation.modeBarHeight)
    }
}

private struct ModeControl: NSViewRepresentable {
    let mode: LookupPresentation.Mode
    let selected: Bool
    let enabled: Bool
    let action: () -> Void

    func makeNSView(context: Context) -> ModeButton { ModeButton(frame: .zero) }

    func updateNSView(_ button: ModeButton, context: Context) {
        button.configure(mode: mode, selected: selected, enabled: enabled, onSelect: action)
    }

    func sizeThatFits(_ proposal: ProposedViewSize, nsView: ModeButton, context: Context) -> CGSize? {
        CGSize(width: ceil(nsView.attributedTitle.size().width) + 10, height: PanelPresentation.modeBarHeight)
    }
}

/// Keep the editor (and its insertion point) active even with full keyboard access.
final class ModeButton: NSButton {
    private var onSelect: (() -> Void)?
    override var acceptsFirstResponder: Bool { false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    func configure(mode: LookupPresentation.Mode, selected: Bool, enabled: Bool,
                   onSelect: @escaping () -> Void) {
        let label: String = switch mode {
        case .translations: "Translations"
        case .synonyms: "Synonyms"
        case .origins: "Origins"
        }
        isBordered = false
        font = .systemFont(ofSize: 13, weight: .medium)
        title = label
        isEnabled = enabled
        contentTintColor = selected ? PanelPalette.ink : PanelPalette.secondary
        toolTip = "\(label) (Command-\(mode.rawValue))"
        setAccessibilityLabel(label)
        setAccessibilitySelected(selected)
        setAccessibilityValue(selected ? "Selected" : "Not selected")
        setAccessibilityHelp("Command-\(mode.rawValue)")
        self.onSelect = onSelect
        target = self
        action = #selector(activate)
    }

    @objc private func activate() {
        if isEnabled { onSelect?() }
    }
}
