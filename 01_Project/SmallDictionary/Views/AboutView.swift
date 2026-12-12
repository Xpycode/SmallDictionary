import AppKit
import SwiftUI

struct AboutView: View {
    private var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "Unknown"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text("About SmallDictionary")
                    .font(.title3.weight(.semibold))
                Text("Version \(version)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Text("Translations from [WikDict](https://wikdict.com), based on Wiktionary • [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/)")
                .font(.callout)
                .fixedSize(horizontal: false, vertical: true)

            Text("Data credits and licenses")
                .font(.headline)
            DataCredits()
                .frame(minHeight: 72, idealHeight: 120, maxHeight: .infinity)

            Text("Copyright © 2026 Luces Umbrarum.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }
}

// Keep the full notices selectable and scrollable even at the minimum Settings size.
// Read once when Settings creates the view. Only explicit link clicks open a browser.
private struct DataCredits: NSViewRepresentable {
    func makeNSView(context: Context) -> NSScrollView {
        let scroll = NSTextView.scrollableTextView()
        scroll.borderType = .bezelBorder
        scroll.autohidesScrollers = false
        guard let view = scroll.documentView as? NSTextView else { return scroll }
        view.isEditable = false
        view.isSelectable = true
        view.textContainerInset = NSSize(width: 6, height: 8)
        view.setAccessibilityLabel("Data credits and licenses")

        do {
            guard let url = Bundle.main.url(forResource: "WordInfoCredits", withExtension: "txt") else {
                throw CocoaError(.fileNoSuchFile)
            }
            let credits = try String(contentsOf: url, encoding: .utf8)
            let text = NSMutableAttributedString(string: credits, attributes: [
                .font: NSFont.systemFont(ofSize: NSFont.systemFontSize),
                .foregroundColor: NSColor.textColor
            ])
            var offset = 0
            for line in credits.components(separatedBy: "\n") {
                let range = NSRange(location: offset, length: line.utf16.count)
                offset += range.length + 1
                // Leave bulk downloads as plain text to prevent accidental multi-GB transfers.
                guard line.hasPrefix("https://"), let link = URL(string: line),
                      !["zip", "gz"].contains(link.pathExtension) else { continue }
                text.addAttribute(.link, value: link, range: range)
            }
            view.textStorage?.setAttributedString(text)
        } catch {
            NSLog("Could not read WordInfoCredits.txt: %@", error.localizedDescription)
            view.string = "Data credits could not be loaded. Please reinstall SmallDictionary."
        }
        return scroll
    }

    func updateNSView(_ scroll: NSScrollView, context: Context) {}
}

#Preview {
    AboutView()
        .padding(24)
        .frame(width: 480, height: 300, alignment: .topLeading)
}
