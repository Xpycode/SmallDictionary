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
        hosting.sizingOptions = [.minSize]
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

    private func switchPage(_ index: Int, in view: NSView) throws {
        let control = try XCTUnwrap(subviews(of: NSSegmentedControl.self, in: view).first)
        control.selectedSegment = index
        XCTAssertTrue(control.sendAction(control.action, to: control.target))
        settle(view)
        XCTAssertEqual(control.accessibilityValue() as? String, control.label(forSegment: index))
    }

    func testGeneralFirstAndSwitchingHasNoExternalEffects() throws {
        let opener = RecordingOpener()
        let login = LaunchAtLogin(backend: .init(status: { .notRegistered },
            setEnabled: { _ in XCTFail("Page selection changed login registration") },
            isWritableVolume: { _ in true }), bundleURL: URL(fileURLWithPath: "/Applications/Test.app"))
        let view = host(SettingsView(loginService: login, supportActions: actions(opener),
                                     onHelp: {}, onRestart: {}, onQuit: {}), size: SettingsView.minimumSize)
        let window = try XCTUnwrap(view.window)
        let top = window.frame.maxY
        let control = try XCTUnwrap(subviews(of: NSSegmentedControl.self, in: view).first)
        XCTAssertEqual(control.selectedSegment, 0)
        XCTAssertEqual(control.label(forSegment: 0), "General")
        XCTAssertEqual(control.label(forSegment: 1), "About & Support")
        XCTAssertLessThan(SettingsView.initialSize.height, 675)
        let recorder = try XCTUnwrap(subviews(of: ShortcutRecorderField.self, in: view).first)
        XCTAssertTrue(window.makeFirstResponder(recorder))
        XCTAssertTrue(recorder.accessibilityPerformPress())
        XCTAssertTrue(recorder.isRecording)
        for title in ["Launch at Login", "Reset to Default", "Help", "Restart", "Quit"] {
            let item = try button(title, in: view)
            XCTAssertTrue(view.bounds.insetBy(dx: 20, dy: 20).contains(item.convert(item.bounds, to: view)), title)
        }
        try switchPage(1, in: view)
        XCTAssertFalse(recorder.isRecording)
        XCTAssertTrue(subviews(of: ShortcutRecorderField.self, in: view).isEmpty)
        XCTAssertEqual(window.frame.maxY, top, accuracy: 1)
        XCTAssertNotNil(try button("Release Notes…", in: view))
        try switchPage(0, in: view)
        XCTAssertEqual(window.frame.maxY, top, accuracy: 1)
        XCTAssertEqual(view.frame.height, SettingsView.minimumSize.height, accuracy: 1)
        XCTAssertTrue(opener.opened.isEmpty)
    }

    func testRetainedWindowKeepsPageAndUserSizeWithoutActivation() throws {
        _ = NSApplication.shared
        let opener = RecordingOpener()
        let support = actions(opener)
        let controller = SettingsWindowController(onHelp: {}, makeSupportActions: { support })
        let window = controller.prepareWindow(service: .inMemory())
        let view = try XCTUnwrap(window.contentView)
        window.setContentSize(NSSize(width: 550, height: 465))
        settle(view)
        XCTAssertEqual(window.contentMinSize, SettingsView.minimumSize)
        let original = window.frame
        try switchPage(1, in: view)
        XCTAssertEqual(window.contentMinSize, SettingsPage.about.minimumSize)
        XCTAssertEqual(window.frame.maxY, original.maxY, accuracy: 1)
        XCTAssertEqual(view.frame.width, 550, accuracy: 1)
        window.close()
        XCTAssertTrue(controller.prepareWindow() === window)
        XCTAssertFalse(window.isVisible)
        XCTAssertEqual(subviews(of: NSSegmentedControl.self, in: view).first?.selectedSegment, 1)
        try switchPage(0, in: view)
        XCTAssertEqual(window.contentMinSize, SettingsView.minimumSize)
        XCTAssertEqual(window.frame, original)
        XCTAssertTrue(opener.opened.isEmpty)
    }

    func testSettingsMinimumFitsActionsAndCredits() throws {
        let opener = RecordingOpener()
        opener.result = false
        let support = actions(opener)
        support.open(.feedback) // Worst case: the recovery row is visible.
        let size = SettingsView.minimumSize
        let view = host(SettingsView(loginService: .inMemory(), supportActions: support,
                                     onHelp: {}, onRestart: {}, onQuit: {}), size: size)

        try switchPage(1, in: view)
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
