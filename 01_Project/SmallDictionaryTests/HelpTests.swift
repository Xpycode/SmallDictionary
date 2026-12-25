import AppKit
import XCTest
@testable import SmallDictionaryTestSupport

@MainActor
final class HelpTests: XCTestCase {
    func testRecorderDoesNotCaptureHelpOnEitherLayout() throws {
        _ = NSApplication.shared
        let field = ShortcutRecorderField(frame: .zero)
        field.commit = { _ in XCTFail("Help must remain available") }
        for key in [27, 44] {
            XCTAssertTrue(field.accessibilityPerformPress())
            let event = try XCTUnwrap(NSEvent.keyEvent(with: .keyDown, location: .zero,
                modifierFlags: [.command, .shift], timestamp: 0, windowNumber: 0, context: nil,
                characters: "?", charactersIgnoringModifiers: "?", isARepeat: false, keyCode: UInt16(key)))
            field.keyDown(with: event)
            XCTAssertFalse(field.isRecording)
        }
    }

    func testLookupPanelRoutesHelpWithoutShowingAWindow() throws {
        _ = NSApplication.shared
        let panel = LookupPanel(contentRect: NSRect(x: 0, y: 0, width: 320, height: 100))
        var requests = 0
        panel.onHelp = { requests += 1 }
        let event = try XCTUnwrap(NSEvent.keyEvent(with: .keyDown, location: .zero,
            modifierFlags: [.command, .shift], timestamp: 0, windowNumber: 0, context: nil,
            characters: "?", charactersIgnoringModifiers: "?", isARepeat: false, keyCode: 44))
        XCTAssertTrue(panel.performKeyEquivalent(with: event))
        XCTAssertEqual(requests, 1)
        XCTAssertFalse(panel.isVisible)
    }

    func testHelpShortcutUsesLayoutAndExactModifiers() throws {
        func matches(_ characters: String, _ flags: NSEvent.ModifierFlags, key: UInt16 = 44) throws -> Bool {
            let event = try XCTUnwrap(NSEvent.keyEvent(with: .keyDown, location: .zero,
                modifierFlags: flags, timestamp: 0, windowNumber: 0, context: nil,
                characters: characters, charactersIgnoringModifiers: characters,
                isARepeat: false, keyCode: key))
            return HelpShortcut.matches(event)
        }
        XCTAssertTrue(try matches("?", [.command, .shift]))
        XCTAssertTrue(try matches("?", [.command, .shift, .capsLock], key: 27))
        XCTAssertFalse(try matches("?", [.shift]))
        XCTAssertFalse(try matches("?", [.option, .command, .shift]))
        XCTAssertFalse(try matches("A", [.command, .shift]))
    }

    func testOfflineHelpSearchAndClearing() throws {
        let resources = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("SmallDictionary/Resources/Help")
        let content = try HelpContent(manifest: "help-manifest", in: XCTUnwrap(Bundle(url: resources)))
        XCTAssertEqual(content.windowTitle, "æsh Help")
        XCTAssertEqual(Set(content.topics.map(\.id)).count, content.topics.count)
        XCTAssertTrue(content.topics.allSatisfy {
            !$0.markdown.contains("restore this help topic") && !$0.markdown.contains("://")
        })
        let model = HelpViewModel(content: content)
        XCTAssertEqual(model.selection, "lookup")
        model.searchText = "commands"
        let snippet = try XCTUnwrap(model.searchHits.first?.snippet)
        XCTAssertFalse(String(snippet.characters).contains("##"))
        model.searchText = "command-shift-question mark"
        model.reconcileSelectionWithFilter()
        XCTAssertEqual(model.selection, "commands")
        XCTAssertNotNil(model.searchHits.first?.snippet)
        model.searchText = "Return looks up"
        XCTAssertTrue(model.searchHits.contains { $0.id == "lookup" && $0.snippet != nil })
        model.searchText = "zzzzz"
        model.reconcileSelectionWithFilter()
        XCTAssertNil(model.selectedTopic)
        model.searchText = ""
        model.reconcileSelectionWithFilter()
        XCTAssertEqual(model.selection, "lookup")
    }

    func testLookupGuidanceIsSearchableOffline() throws {
        let resources = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("SmallDictionary/Resources/Help")
        let content = try HelpContent(manifest: "help-manifest", in: XCTUnwrap(Bundle(url: resources)))
        let model = HelpViewModel(content: content)
        for (topic, queries) in [
            "commands": ["Command-Left Bracket", "Command-Option-5", "Recent searches"],
            "lookup": ["Clear Recents", "Add to Personal Dictionary", "Word language",
                       "part of speech", "bookmark"],
            "settings": ["General", "About & Support", "credits"]
        ] {
            for query in queries {
                model.searchText = query
                XCTAssertTrue(model.searchHits.contains { $0.id == topic && $0.snippet != nil },
                              "Missing \(query) in \(topic)")
            }
        }
    }

    func testSettingsHelpCoversSupportButtons() throws {
        let resources = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("SmallDictionary/Resources/Help")
        let content = try HelpContent(manifest: "help-manifest", in: XCTUnwrap(Bundle(url: resources)))
        let settings = try XCTUnwrap(content.topics.first { $0.id == "settings" })
        for label in ["Send Feedback…", "Leave a Tip", "Release Notes…"] {
            XCTAssertTrue(settings.markdown.contains(label), label)
        }
        let model = HelpViewModel(content: content)
        for query in ["feedback", "tip"] {
            model.searchText = query
            XCTAssertTrue(model.searchHits.contains { $0.topic.id == "settings" }, query)
        }
    }
}
