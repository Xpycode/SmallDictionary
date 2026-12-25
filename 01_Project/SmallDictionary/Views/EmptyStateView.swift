import SwiftUI

@MainActor
struct MissRowLayout {
    static let title = "Add to Personal Dictionary…"
    static let buttonSize = NSButton(title: title, target: nil, action: nil).fittingSize
    let stacked: Bool
    let height: CGFloat

    init(width: CGFloat, message: String, showsAdd: Bool) {
        let textWidth = ceil((message as NSString).size(withAttributes: [.font: NSFont.systemFont(ofSize: 14)]).width)
        // Horizontal padding, icon, two gaps, message and native button.
        stacked = showsAdd && width < 36 + 18 + 20 + textWidth + Self.buttonSize.width
        height = PanelPresentation.noMatchRowHeight + (stacked ? Self.buttonSize.height + 4 : 0)
    }
}

struct EmptyStateView: View {
    let viewModel: LookupViewModel
    let width: CGFloat
    let open: ((PersonalEditorRequest?) -> Void)?

    private var message: String {
        "No matches for “\(viewModel.presentation.query.trimmingCharacters(in: .whitespacesAndNewlines))”"
    }

    private var showsAdd: Bool {
        // Keep the accepted row in place, disabled, until the next page arrives.
        return open != nil && viewModel.displayedMiss != nil
    }

    var row: MissRowLayout {
        MissRowLayout(width: width, message: message, showsAdd: showsAdd)
    }

    @ViewBuilder private var addButton: some View {
        if showsAdd, let open {
            let miss = viewModel.currentMiss
            AppKitButton(title: MissRowLayout.title) {
                guard let miss, let request = viewModel.requestForMiss(miss) else { return }
                open(request)
            }
            .id(viewModel.presentation.generation)
            .disabled(miss == nil)
            .fixedSize()
        }
    }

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
            let layout = row
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 10) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 15, weight: .light))
                        .frame(width: 18)
                    Text(message)
                        .font(.system(size: 14))
                        .lineLimit(1)
                    Spacer(minLength: 0)
                    if !layout.stacked { addButton }
                }
                .foregroundStyle(Color(nsColor: PanelPalette.secondary))
                .frame(height: PanelPresentation.noMatchRowHeight)
                if layout.stacked { addButton.padding(.leading, 28) }
            }
            .padding(.horizontal, 18)
            .frame(height: layout.height)
        case .databaseUnavailable:
            VStack(spacing: 6) {
                Text("Dictionary unavailable")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Color(nsColor: PanelPalette.secondary))
                Text("Restart æsh and try again. If the problem continues, reinstall æsh.")
                    .font(.callout)
                    .foregroundStyle(Color(nsColor: PanelPalette.secondary))
                    .multilineTextAlignment(.center)
            }
            // Fixed height so the panel's height math stays exact.
            .frame(height: PanelPresentation.unavailableHeight, alignment: .center)
            .padding(.horizontal, 12)
        case .results:
            EmptyView()
        }
    }
}
