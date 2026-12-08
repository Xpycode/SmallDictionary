import SwiftUI

// MARK: - AboutView
//
// The About section of the settings window: app name, version from the bundle,
// and the required data attribution (WikDict / Wiktionary, CC BY-SA 4.0).
//
// The app itself makes no network requests: the links hand their URL to the
// system's openURL behaviour, which opens the user's browser only if clicked.
// All copy is plain visible prose; key names, if ever mentioned, are spelled out.

struct AboutView: View {

    // MARK: - Bundle version

    /// Marketing version from the app bundle (CFBundleShortVersionString, set
    /// from MARKETING_VERSION by xcodegen). Falls back to "Unknown" rather than
    /// trapping when the key is missing (e.g. the view hosted outside the app).
    private var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "Unknown"
    }

    // MARK: - Attribution URLs
    // Constant literals, so force-unwrapping cannot trap.

    private static let licenseURL = URL(string: "https://creativecommons.org/licenses/by-sa/4.0/")!
    private static let wikdictURL = URL(string: "https://wikdict.com")!

    // MARK: - Body

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("About")
                .font(.title3.weight(.semibold))

            VStack(alignment: .leading, spacing: 4) {
                Text("SmallDictionary")
                    .font(.headline)
                Text("Version \(version)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Text("Dictionary data is provided by WikDict, derived from Wiktionary, and is licensed under CC BY-SA 4.0.")
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            VStack(alignment: .leading, spacing: 4) {
                Link("View the CC BY-SA 4.0 license", destination: Self.licenseURL)
                Link("Visit wikdict.com", destination: Self.wikdictURL)
            }

            Text("Copyright © 2026 Luces Umbrarum.")
                .font(.caption2)
                .foregroundStyle(.tertiary)
        }
    }
}

// MARK: - Preview

#Preview {
    AboutView()
        .padding(24)
        .frame(width: 480, height: 300, alignment: .topLeading)
}
