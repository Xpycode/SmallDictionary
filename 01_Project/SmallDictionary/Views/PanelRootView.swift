import SwiftUI

/// Wave-2 placeholder content for the lookup panel. Centered app name plus a
/// caption marking where wave 3's search field and results list will go.
///
/// Sizing note: `LookupPanelController` is the sole authority on the panel's
/// frame (its hosting view clears `sizingOptions`), so this view must fill the
/// offered space rather than propose its own size — hence the
/// `maxWidth/maxHeight: .infinity` frame.
struct PanelRootView: View {

    /// Corner radius of the panel's clipped shape.
    private static let cornerRadius: CGFloat = 16

    var body: some View {
        // Continuous rounded shape — used for clip and edge stroke so corners
        // are always sharp at the radius, never pixel-leaking.
        let panelShape = RoundedRectangle(cornerRadius: Self.cornerRadius, style: .continuous)

        ZStack {
            // Behind-window blur layer — must be the bottommost layer.
            VisualEffectView()

            // Faint 1px edge — the ambient shadow already separates the panel,
            // so this is a whisper, not a hard rectangle.
            panelShape
                .strokeBorder(Color(nsColor: .separatorColor).opacity(0.5), lineWidth: 1)

            VStack(spacing: 8) {
                Text("SmallDictionary")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(.secondary)

                Text("Wave 3 installs search here")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .clipShape(panelShape)
    }
}
