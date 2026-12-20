import AppKit
import XCTest
@testable import SmallDictionaryTestSupport

@MainActor
final class PersonalDictionaryActionTests: XCTestCase {
    func testMenuUsesCurrentQueryAndOriginalIdentityForReverseResult() async throws {
        let board = NSPasteboard(name: .init(UUID().uuidString))
        defer { board.releaseGlobally() }
        let entry = PersonalDictionaryEntry(language: .english, headword: "outage",
                                            translation: "Ausfall", note: "service", showInReverse: true)
        var reverse = LookupResult(lang: .german, headword: "Ausfall", translations: ["outage", "failure"],
                                   maxScore: nil, relImportance: nil)
        reverse.personalEntries = ["outage": entry]
        let page = LookupPage.loaded([reverse])
        let store = DictionaryStore(databaseURL: FileManager.default.temporaryDirectory.appending(path: UUID().uuidString))
        let model = LookupViewModel(store: store, pasteboard: board, debounceInterval: .zero,
                                    lookup: { ["Ausfall", "Aus"].contains($0) ? page : .noMatch })
        model.query = "Ausfall"
        await model.searchTask?.value
        XCTAssertEqual(model.addPersonalRequest.entry.headword, "Ausfall")
        XCTAssertEqual(model.editPersonalRequest?.entry, entry)
        XCTAssertEqual(model.editPersonalRequest?.isSaved, true)

        model.selectTarget(try XCTUnwrap(model.presentation.selectableTargets.last?.id))
        let edit = try XCTUnwrap(model.editPersonalRequest)
        XCTAssertEqual(edit.entry.original, .init(language: .german, headword: "Ausfall", translation: "failure"))
        XCTAssertFalse(edit.isSaved)

        model.query = "Aus"
        await model.searchTask?.value
        XCTAssertEqual(model.addPersonalRequest.entry.headword, "Aus")
        model.selectTarget(try XCTUnwrap(model.presentation.selectableTargets.first?.id))
        XCTAssertEqual(model.addPersonalRequest.entry.headword, "Ausfall")

        model.query = "new word"
        XCTAssertNil(model.editPersonalRequest)
        XCTAssertEqual(model.addPersonalRequest.entry.headword, "new word")
        await model.searchTask?.value
        XCTAssertNil(model.editPersonalRequest)
        XCTAssertFalse(model.addPersonalRequest.entry.showInReverse)
    }
}
