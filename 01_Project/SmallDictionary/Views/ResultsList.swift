import SwiftUI

/// File-scope alias: `CopyTarget` nests inside `LookupViewModel`.
private typealias CopyTarget = LookupViewModel.CopyTarget

/// Display-only results list for the lookup panel: one compact row per hit —
/// headword prominent, lookup direction as a small caption, translations
/// visible and individually copyable. All copy affordances are click targets
/// routed through the view model's copy actions; copy labels are plain words
/// ("Copy", "Copied") — no key or gesture glyphs.
struct ResultsList: View {

    let viewModel: LookupViewModel

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 10) {
                ForEach(viewModel.results) { result in
                    ResultRow(viewModel: viewModel, result: result)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
        }
    }
}

// MARK: - ResultRow (private)

private struct ResultRow: View {

    let viewModel: LookupViewModel
    let result: LookupResult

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
        HStack(alignment: .top, spacing: 8) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(result.headword)
                        .font(.system(size: 14, weight: .semibold))
                    Text(directionLabel)
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                }
                ForEach(result.translations.indices, id: \.self) { index in
                    TranslationLine(
                        text: result.translations[index],
                        showsCopied: viewModel.lastCopied
                            == CopyTarget(resultID: result.id, translationIndex: index),
                        onCopy: { viewModel.copyTranslation(index, of: result) }
                    )
                }
            }
            Spacer(minLength: 8)
            Text(wholeResultCopied ? "Copied" : "Copy")
                .font(.caption)
                .foregroundStyle(.secondary)
                .onTapGesture { viewModel.copyResult(result) }
        }
        .padding(.vertical, 1)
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
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
                .onTapGesture(perform: onCopy)
            if showsCopied {
                Text("Copied")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
    }
}
