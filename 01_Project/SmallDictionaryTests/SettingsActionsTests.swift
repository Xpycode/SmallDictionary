import AppKit
import SwiftUI
import XCTest
@testable import SmallDictionaryTestSupport

@MainActor
private final class RecordingOpener: URLOpening {
    var result = true
    private(set) var opened: [URL] = []

    func open(_ url: URL) -> Bool {
        opened.append(url)
        return result
    }
}

/// Lays out the real Settings content in an offscreen window (never ordered
/// front) so button frames and the credits height can be measured.
@MainActor
final class SettingsActionsTests: XCTestCase {
    /// A private pasteboard per test, so Copy Link never touches the user's clipboard.
    private func makePasteboard() -> NSPasteboard {
        let pasteboard = NSPasteboard(name: NSPasteboard.Name("SettingsActionsTests-\(UUID().uuidString)"))
        addTeardownBlock { pasteboard.releaseGlobally() }
        return pasteboard
    }

    private func host<V: View>(_ view: V, size: NSSize) -> NSView {
        _ = NSApplication.shared
        let window = NSWindow(contentRect: NSRect(origin: .zero, size: size),
                              styleMask: [.titled], backing: .buffered, defer: true)
        window.isReleasedWhenClosed = false
        let hosting = NSHostingView(rootView: view)
        hosting.frame = NSRect(origin: .zero, size: size)
        window.contentView = hosting
        settle(hosting)
        addTeardownBlock { window.close() }
        return hosting
    }

    private func settle(_ view: NSView) {
        for _ in 0..<3 {
            RunLoop.main.run(until: Date().addingTimeInterval(0.02))
            view.layoutSubtreeIfNeeded()
        }
    }

    private func subviews<T: NSView>(of type: T.Type, in view: NSView) -> [T] {
        view.subviews.flatMap { ($0 as? T).map { [$0] } ?? [] + subviews(of: type, in: $0) }
    }

    private func button(_ title: String, in view: NSView) throws -> NSButton {
        try XCTUnwrap(subviews(of: NSButton.self, in: view).first { $0.title == title }, title)
    }

    private func actions(_ opener: RecordingOpener, pasteboard: NSPasteboard? = nil) -> SupportActions {
        SupportActions(opener: opener, version: "1.1", build: "7", pasteboard: pasteboard ?? makePasteboard())
    }

    func testEachButtonOpensItsDestination() throws {
        let opener = RecordingOpener()
        let view = host(SupportActionsView(actions: actions(opener)), size: NSSize(width: 432, height: 120))
        for destination in SupportDestination.allCases {
            try button(destination.buttonTitle, in: view).performClick(nil)
        }
        XCTAssertEqual(opener.opened, SupportDestination.allCases.map {
            SupportLinks.url(for: $0, version: "1.1", build: "7")
        })
        XCTAssertTrue(subviews(of: NSButton.self, in: view).allSatisfy { $0.title != "Copy Link" })
    }

    func testFailureShowsCopyLinkRecovery() throws {
        let opener = RecordingOpener()
        opener.result = false
        let pasteboard = makePasteboard()
        let view = host(SupportActionsView(actions: actions(opener, pasteboard: pasteboard)),
                        size: NSSize(width: 432, height: 120))
        let tipURL = SupportLinks.url(for: .tip, version: "1.1", build: "7")

        try button("Leave a Tip", in: view).performClick(nil)
        settle(view)
        XCTAssertNil(pasteboard.string(forType: .string), "Failure alone must not copy")

        try button("Copy Link", in: view).performClick(nil)
        XCTAssertEqual(pasteboard.string(forType: .string), tipURL.absoluteString)

        opener.result = true
        try button("Try Again", in: view).performClick(nil)
        settle(view)
        XCTAssertEqual(opener.opened, [tipURL, tipURL])
        XCTAssertTrue(subviews(of: NSButton.self, in: view).allSatisfy { $0.title != "Copy Link" })
    }

    func testSettingsMinimumFitsActionsAndCredits() throws {
        let opener = RecordingOpener()
        opener.result = false
        let support = actions(opener)
        support.open(.feedback) // Worst case: the recovery row is visible.
        let size = SettingsView.minimumSize
        let view = host(SettingsView(loginService: .inMemory(), supportActions: support,
                                     onHelp: {}, onRestart: {}, onQuit: {}), size: size)

        for title in ["Send Feedback…", "Try Again", "Help", "Restart", "Quit"] {
            let frame = try button(title, in: view).convert(button(title, in: view).bounds, to: view)
            // The content keeps its 24 pt padding: nothing may be squeezed into the margin.
            let content = view.bounds.insetBy(dx: 23.5, dy: 23.5)
            XCTAssertTrue(content.contains(frame), "\(title) at \(frame) outside \(content)")
        }
        let credits = try XCTUnwrap(subviews(of: NSScrollView.self, in: view)
            .first { $0.documentView?.accessibilityLabel() == "Data credits and licenses" })
        XCTAssertGreaterThanOrEqual(credits.frame.height, 72)
        XCTAssertGreaterThanOrEqual(SettingsView.initialSize.width, size.width)
        XCTAssertGreaterThanOrEqual(SettingsView.initialSize.height, size.height)
    }
}
