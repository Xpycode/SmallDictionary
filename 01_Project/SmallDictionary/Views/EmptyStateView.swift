import SwiftUI

/// The non-results states of the lookup panel (wave 6 restyle):
/// `.idle` renders nothing (the panel collapses to the bare search bar,
/// Spotlight-style); `.noMatch` is a compact "no matches" row; a database
/// error is a fixed-height message block. In `.results` it renders nothing;
/// the caller shows the results list instead.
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
            // Bare bar — the idle state shows nothing below the search row.
            EmptyView()
        case .noMatch:
            // Compact launcher-style row (LaunchAway "No results" pattern):
            // fixed 40pt height, quiet placeholder color.
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 15, weight: .light))
                    .foregroundStyle(Color(nsColor: PanelPalette.secondary))
                Text("No matches for “\(viewModel.trimmedQuery)”")
                    .font(.system(size: 14))
                    .foregroundStyle(Color(nsColor: PanelPalette.secondary))
                    .lineLimit(1)
                    .truncationMode(.tail)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 18)
            .frame(height: PanelPresentation.noMatchRowHeight, alignment: .center)
        case .databaseUnavailable(let reason):
            VStack(spacing: 6) {
                Text("Dictionary unavailable")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Color(nsColor: PanelPalette.secondary))
                Text("The dictionary database could not be opened. If this keeps happening, reinstall the app.")
                    .font(.caption)
                    .foregroundStyle(Color(nsColor: PanelPalette.secondary))
                    .multilineTextAlignment(.center)
                Text(reason)
                    .font(.caption2)
                    .foregroundStyle(Color(nsColor: PanelPalette.secondary))
                    .lineLimit(4)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 12)
            }
            // Fixed height so the panel's height math stays exact.
            .frame(height: PanelPresentation.unavailableHeight, alignment: .center)
            .padding(.horizontal, 12)
        case .results:
            EmptyView()
        }
    }
}
