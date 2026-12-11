import SwiftUI

/// File-scope alias: `CopyTarget` nests inside `LookupViewModel`.
private typealias CopyTarget = LookupViewModel.CopyTarget

/// Results list for the lookup panel: one fixed-height row per hit with a
/// rounded keyboard-selection fill and a quieter hover fill, scrollbars hidden
/// (launcher convention). Rows are two columns (2026-12-11): the original word
/// small and quiet on the left, the translations large on the right — the
/// translation is what the user came for. Rows render to `PanelPresentation`
/// metrics — fixed line frames — so the laid-out height always matches the
/// panel's height math.
///
/// Copy affordances: clicking a translation copies exactly that translation;
/// the row's "Copy" label (shown on the selected or hovered row only) copies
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
                        .frame(height: PanelPresentation.rowHeight(for: result))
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

    /// Compact direction tag under the original word; VoiceOver reads the
    /// spelled-out form.
    private var directionTag: (short: String, spoken: String) {
        switch result.lang {
        case .german: return ("DE → EN", "German to English")
        case .english: return ("EN → DE", "English to German")
        }
    }

    private var wholeResultCopied: Bool {
        viewModel.lastCopied == CopyTarget(resultID: result.id, translationIndex: nil)
    }

    /// "Copy" stays out of the way until the row is selected or hovered (or
    /// is confirming a copy).
    private var showsCopyLabel: Bool {
        isSelected || isHovered || wholeResultCopied
    }

    var body: some View {
        // Fixed line frames mirror PanelPresentation.rowHeight: 7pt vertical
        // padding; left column 17pt per original-word line + 13pt tag; right
        // column 20pt per translation.
        let headwordLines = PanelPresentation.headwordLineCount(result.headword)
        HStack(alignment: .firstTextBaseline, spacing: PanelPresentation.columnGap) {
            VStack(alignment: .leading, spacing: 0) {
                Text(result.headword)
                    .font(.system(size: PanelPresentation.headwordFontSize, weight: .medium))
                    .foregroundStyle(.secondary)
                    .lineLimit(headwordLines)
                    .truncationMode(.tail)
                    .frame(
                        height: PanelPresentation.headwordLineHeight * CGFloat(headwordLines),
                        alignment: .topLeading
                    )
                Text(directionTag.short)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(.tertiary)
                    .lineLimit(1)
                    .frame(height: PanelPresentation.directionTagLineHeight, alignment: .leading)
                    .accessibilityLabel(directionTag.spoken)
            }
            .frame(width: PanelPresentation.headwordColumnWidth, alignment: .leading)

            HStack(alignment: .firstTextBaseline, spacing: 8) {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(result.translations.indices, id: \.self) { index in
                        TranslationLine(
                            text: result.translations[index],
                            showsCopied: viewModel.lastCopied
                                == CopyTarget(resultID: result.id, translationIndex: index),
                            onCopy: { viewModel.copyTranslation(index, of: result) }
                        )
                        .frame(height: PanelPresentation.translationLineHeight, alignment: .center)
                    }
                }
                Spacer(minLength: 0)
                if showsCopyLabel {
                    Text(wholeResultCopied ? "Copied" : "Copy")
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                        .frame(height: PanelPresentation.translationLineHeight, alignment: .center)
                        .onTapGesture { viewModel.copyResult(result) }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.vertical, PanelPresentation.rowVerticalPadding)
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
                .font(.system(size: PanelPresentation.translationFontSize))
                .foregroundStyle(.primary)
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
