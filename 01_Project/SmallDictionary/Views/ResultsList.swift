import SwiftUI

/// File-scope alias: `CopyTarget` nests inside `LookupViewModel`.
private typealias CopyTarget = LookupViewModel.CopyTarget

/// Results list for the lookup panel (wave 6 restyle): one fixed-height row
/// per hit with a rounded keyboard-selection fill and a quieter hover fill,
/// scrollbars hidden (launcher convention). Rows render to
/// `PanelPresentation` metrics — fixed line frames, single-line truncation —
/// so the laid-out height always matches the panel's height math.
///
/// Copy affordances are unchanged from the original design: clicking a
/// translation copies exactly that translation; the row's "Copy" label copies
/// the whole result. Copy labels are plain words ("Copy", "Copied") — no key
/// or gesture glyphs.
struct ResultsList: View {

    let viewModel: LookupViewModel

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(showsIndicators: false) {
                LazyVStack(alignment: .leading, spacing: PanelPresentation.rowSpacing) {
                    ForEach(viewModel.results) { result in
                        ResultRow(
                            viewModel: viewModel,
                            result: result,
                            isSelected: viewModel.selectedResultID == result.id
                        )
                        .frame(height: PanelPresentation.rowHeight(
                            translationCount: result.translations.count
                        ))
                        // Stable identity for ScrollViewReader anchoring.
                        .id(result.id)
                    }
                }
                .padding(.horizontal, 6)
                .padding(.vertical, PanelPresentation.listVerticalPadding)
            }
            // Keep the keyboard-highlighted row visible. Selection only moves
            // via the arrow keys (hover does not select), so there is no
            // hover→scroll feedback loop to guard against.
            .onChange(of: viewModel.selectedResultID) { _, selectedID in
                guard let selectedID else { return }
                withAnimation(.easeInOut(duration: 0.1)) {
                    proxy.scrollTo(selectedID, anchor: .center)
                }
            }
        }
    }
}

// MARK: - ResultRow (private)

private struct ResultRow: View {

    let viewModel: LookupViewModel
    let result: LookupResult
    let isSelected: Bool

    @State private var isHovered = false

    /// Direction implied by the row's language, spelled out per house rule.
    private var directionLabel: String {
        switch result.lang {
        case .german: return "German to English"
        case .english: return "English to German"
        }
    }

    private var wholeResultCopied: Bool {
        viewModel.lastCopied == CopyTarget(resultID: result.id, translationIndex: nil)
    }

    var body: some View {
        // Fixed line frames mirror PanelPresentation.rowHeight: 7pt vertical
        // padding, a 20pt headword line, a 17pt line per translation.
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(result.headword)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .frame(height: 20, alignment: .center)
                Text(directionLabel)
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
                    .lineLimit(1)
                Spacer(minLength: 8)
                Text(wholeResultCopied ? "Copied" : "Copy")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
                    .onTapGesture { viewModel.copyResult(result) }
            }
            ForEach(result.translations.indices, id: \.self) { index in
                TranslationLine(
                    text: result.translations[index],
                    showsCopied: viewModel.lastCopied
                        == CopyTarget(resultID: result.id, translationIndex: index),
                    onCopy: { viewModel.copyTranslation(index, of: result) }
                )
                .frame(height: 17, alignment: .center)
            }
        }
        .padding(.vertical, 7)
        .padding(.horizontal, 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(rowBackground)
        .contentShape(Rectangle())
        .onHover { hovering in isHovered = hovering }
    }

    /// Rounded fill behind the row: accent-tinted for the keyboard selection,
    /// a whisper of label color for hover (scheme-adaptive via .labelColor).
    @ViewBuilder
    private var rowBackground: some View {
        ZStack {
            if isSelected {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Color(nsColor: .controlAccentColor).opacity(0.25))
            } else if isHovered {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Color(nsColor: .labelColor).opacity(0.06))
            }
        }
    }
}

// MARK: - TranslationLine (private)

/// One translation of a hit: clicking it copies exactly this translation and
/// briefly confirms with an inline "Copied" tag. A click target, not a
/// button, so clicking never moves first responder away from the search field.
private struct TranslationLine: View {

    let text: String
    let showsCopied: Bool
    let onCopy: () -> Void

    var body: some View {
        HStack(spacing: 4) {
            Text(text)
                .font(.system(size: 12.5))
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .truncationMode(.tail)
                .onTapGesture(perform: onCopy)
            if showsCopied {
                Text("Copied")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
    }
}
