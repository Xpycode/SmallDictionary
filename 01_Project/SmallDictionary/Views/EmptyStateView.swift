import SwiftUI

/// The non-results states of the lookup panel — empty input (start), no
/// match, and database error — each with short plain-language copy. In
/// `.results` it renders nothing; the caller shows the results list instead.
/// Fills the offered space and centers its message (the panel's hosting view
/// owns sizing, so views must not propose their own size).
struct EmptyStateView: View {

    let viewModel: LookupViewModel

    var body: some View {
        content
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    @ViewBuilder
    private var content: some View {
        switch viewModel.phase {
        case .idle:
            message(
                title: "Type a word to look it up",
                caption: "Click a translation to copy it."
            )
        case .noMatch:
            message(
                title: "No matches",
                caption: "Nothing found for “\(viewModel.trimmedQuery)”."
            )
        case .databaseUnavailable(let reason):
            VStack(spacing: 6) {
                Text("Dictionary unavailable")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(.secondary)
                Text("The dictionary database could not be opened. If this keeps happening, reinstall the app.")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
                    .multilineTextAlignment(.center)
                Text(reason)
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
                    .lineLimit(4)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 12)
            }
        case .results:
            EmptyView()
        }
    }

    private func message(title: String, caption: String) -> some View {
        VStack(spacing: 6) {
            Text(title)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(.secondary)
            Text(caption)
                .font(.caption)
                .foregroundStyle(.tertiary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 12)
        }
    }
}
