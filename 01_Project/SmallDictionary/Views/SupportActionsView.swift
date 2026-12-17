import SwiftUI

// MARK: - SupportActionsView
//
// Settings row with the three browser actions. Each button only asks macOS to
// open a page in the default browser; æsh itself makes no network requests.
// When macOS cannot open the page, an inline message offers Copy Link (copies
// only on that click) and Try Again.

struct SupportActionsView: View {
    let actions: SupportActions

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                ForEach(SupportDestination.allCases, id: \.self) { destination in
                    AppKitButton(title: destination.buttonTitle) { actions.open(destination) }
                }
            }
            .fixedSize(horizontal: false, vertical: true)

            if let failure = actions.failure {
                HStack(spacing: 10) {
                    Text("Couldn’t open \(failure.destination.pageName) in your browser.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    AppKitButton(title: "Copy Link") { actions.copyFailedLink() }
                    AppKitButton(title: "Try Again") { actions.retry() }
                }
                .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

extension SupportDestination {
    var buttonTitle: String {
        switch self {
        case .feedback: "Send Feedback…"
        case .tip: "Leave a Tip"
        case .releaseNotes: "Release Notes…"
        }
    }

    var pageName: String {
        switch self {
        case .feedback: "the feedback page"
        case .tip: "the tip page"
        case .releaseNotes: "the release notes"
        }
    }
}
