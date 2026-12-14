import AppKit
import XCTest
@testable import SmallDictionaryTestSupport

/// File-scope alias: `CopyTarget` nests inside `LookupViewModel`.
private typealias CopyTarget = LookupViewModel.CopyTarget

/// LookupViewModelTests — exercises the debounced search pipeline, stale-query
/// cancellation, all published states, copy-to-pasteboard and reset against
/// the committed fixture store.
///
/// Determinism: the view model's debounce and copy-confirmation delays both
/// run through the injected `sleep` closure, which the `ScriptedSleeper`
/// below stands in for. Every "sleep" suspends until the test explicitly
/// releases it, so no test ever really waits and no interleaving is left to
/// chance. The pasteboard is always a private `NSPasteboard.withUniqueName()`
/// — the user's real clipboard is never touched.
@MainActor
final class LookupViewModelTests: XCTestCase {

    // MARK: - Expected fixture results
    //
    // The fixture is committed and stable, so exact expected sequences are
    // the strongest assertions (see DictionaryStoreTests for the same data).

    /// "haus": exact, prefix, then substring fallback.
    private let hausHeadwords = ["Haus", "häuslich", "Bauernhaus", "zu Hause", "nach Hause"]

    /// "house": a single English exact hit — a different result page from
    /// "haus", which is what the stale-cancellation proof needs.
    private let houseHeadwords = ["house"]

    // MARK: - Fixtures

    private var fixtureURL: URL {
        get throws {
            try XCTUnwrap(
                Bundle(for: LookupViewModelTests.self).url(forResource: "fixture", withExtension: "sqlite3"),
                "fixture.sqlite3 is missing from the test bundle resources."
            )
        }
    }

    /// Unique, never-existing path (database-unavailable error state).
    private var missingDatabaseURL: URL {
        FileManager.default.temporaryDirectory
            .appendingPathComponent("sd-vm-tests-missing-\(UUID().uuidString).sqlite3")
    }

    // MARK: - Factory

    /// Builds a view model wired to the fixture store, a private pasteboard
    /// and a scripted sleeper, plus the sleeper itself for test control.
    private func makeViewModel(
        store: DictionaryStore? = nil,
        pasteboard: NSPasteboard = NSPasteboard.withUniqueName()
    ) throws -> (viewModel: LookupViewModel, sleeper: ScriptedSleeper) {
        let sleeper = ScriptedSleeper()
        let resolvedStore = try store ?? DictionaryStore(databaseURL: fixtureURL)
        let viewModel = LookupViewModel(
            store: resolvedStore,
            pasteboard: pasteboard,
            sleep: { try await sleeper.sleepOnce($0) }
        )
        return (viewModel, sleeper)
    }

    /// Drives one full search: waits for the debounce sleep request, releases
    /// it, then awaits the pipeline task so the published state is final.
    private func runSearch(on viewModel: LookupViewModel, sleeper: ScriptedSleeper) async {
        await sleeper.waitForRequests(1)
        sleeper.releaseAll()
        await viewModel.searchTask?.value
    }

    private struct InfoFake: WordInfoProviding {
        var gate: ScriptedSleeper?
        var includeTerms = true
        var fails = false

        func wordInfo(for keys: [WordInfo.Key]) async throws -> [WordInfo] {
            // Deliberately ignore cancellation while suspended.
            if let gate { try await gate.sleepOnce(.zero) }
            if fails { throw CocoaError(.fileReadCorruptFile) }
            guard keys == [.init(language: .german, headword: "Haus")] else { return [] }
            let group = WordInfo.Group(id: 1, gloss: nil, terms: [
                .init(id: 1, text: "Gebäude", tag: nil, relation: .synonym),
                .init(id: 2, text: "outside", tag: nil, relation: .opposite)
            ])
            return [WordInfo(key: keys[0], groups: includeTerms ? [group] : [], origins: [
                .init(id: 1, text: "Perhaps from…", sourceTitle: "Haus"),
                .init(id: 2, text: "Unknown.", sourceTitle: "Haus")
            ])]
        }
    }

    private func infoModel(_ provider: InfoFake, board: NSPasteboard = .withUniqueName()) throws -> LookupViewModel {
        LookupViewModel(store: try DictionaryStore(databaseURL: fixtureURL),
                        wordInfoProvider: provider, pasteboard: board, sleep: { _ in })
    }

    func testTranslationsPublishFirstAndDelayedInfoPreservesHiddenSelection() async throws {
        let gate = ScriptedSleeper()
        let model = try infoModel(InfoFake(gate: gate))
        model.query = "haus"
        await model.searchTask?.value
        XCTAssertEqual(model.results.map(\.headword), hausHeadwords)
        XCTAssertFalse(model.presentation.showsModeBar)
        XCTAssertFalse(model.cycleMode())
        model.moveSelectionDown()
        let selection = try XCTUnwrap(model.selectedTarget)
        model.panelDidHide()
        await gate.waitForRequests(1)
        gate.releaseAll()
        await model.wordInfoTask?.value
        XCTAssertTrue(model.presentation.showsModeBar)
        XCTAssertEqual(model.mode, .translations)
        XCTAssertEqual(model.selectedTarget, selection)
        XCTAssertTrue(model.cycleMode())
        XCTAssertEqual(model.mode, .synonyms)
        model.moveSelectionDown()
        model.panelDidHide()
        XCTAssertEqual(model.mode, .synonyms)
        XCTAssertEqual(model.selectedTarget?.text, "outside")
        XCTAssertTrue(model.cycleMode())
        XCTAssertEqual(model.mode, .origins)
        XCTAssertTrue(model.cycleMode())
        XCTAssertEqual(model.mode, .translations)
        XCTAssertTrue(model.cycleMode(backwards: true))
        XCTAssertEqual(model.mode, .origins)
        XCTAssertEqual(model.handleEscape(), .clearedQuery)
        XCTAssertEqual(model.mode, .translations)
        XCTAssertFalse(model.presentation.showsModeBar)
        XCTAssertEqual(model.handleEscape(), .dismissPanel)
    }

    func testOriginsSkipDisabledSynonymsAndCloseWithoutCopy() async throws {
        let board = NSPasteboard.withUniqueName()
        board.setString("untouched", forType: .string)
        let model = try infoModel(InfoFake(includeTerms: false), board: board)
        model.query = "haus"
        await model.searchTask?.value
        await model.wordInfoTask?.value
        let translation = try XCTUnwrap(model.selectedTarget)
        XCTAssertFalse(model.selectMode(.synonyms))
        XCTAssertEqual(model.selectedTarget, translation)
        XCTAssertTrue(model.cycleMode())
        XCTAssertEqual(model.mode, .origins)
        XCTAssertEqual(model.presentation.originSections.first?.origins.map(\.text), ["Perhaps from…", "Unknown."])
        XCTAssertTrue(model.presentation.selectableTargets.isEmpty)
        model.moveSelectionDown()
        model.selectTarget(translation.id)
        XCTAssertNil(model.selectedTargetID)
        XCTAssertFalse(model.copyTarget(translation.id))
        XCTAssertFalse(model.lookUpSelectedWord())
        XCTAssertEqual(model.footerAction, .close)
        XCTAssertEqual(model.confirmAction(), .dismiss)
        XCTAssertEqual(board.string(forType: .string), "untouched")
        XCTAssertTrue(model.cycleMode(backwards: true))
        XCTAssertEqual(model.mode, .translations)
        XCTAssertTrue(model.selectMode(.origins))
    }

    func testSynonymAndOppositeCopyAndFreshLookupUseOnlySelectedTerm() async throws {
        for word in ["Gebäude", "outside"] {
            let board = NSPasteboard.withUniqueName()
            let model = try infoModel(InfoFake(), board: board)
            model.query = "haus"
            await model.searchTask?.value
            await model.wordInfoTask?.value
            XCTAssertTrue(model.selectMode(.synonyms))
            if word == "outside" { model.moveSelectionDown() }
            XCTAssertEqual(model.footerAction, .copyAndLookUp(word))
            XCTAssertEqual(model.confirmAction(command: true), .copiedAndDismiss)
            XCTAssertEqual(model.lastCopied?.termID, model.selectedTargetID)
            XCTAssertEqual(board.string(forType: .string), word)
            let count = board.changeCount
            XCTAssertTrue(model.lookUpSelectedWord())
            XCTAssertEqual(model.query, word)
            XCTAssertEqual(model.mode, .translations)
            XCTAssertFalse(model.presentation.showsModeBar)
            XCTAssertEqual(model.confirmAction(), .lookupStarted)
            await model.searchTask?.value
            XCTAssertEqual(board.changeCount, count)
        }
    }

    func testRepeatedQueryRejectsRetainedAndReplacedPageActionsAndLateReads() async throws {
        let gate = ScriptedSleeper()
        let board = NSPasteboard.withUniqueName()
        let model = try infoModel(InfoFake(gate: gate), board: board)
        model.query = "haus"
        await model.searchTask?.value
        let oldTask = try XCTUnwrap(model.wordInfoTask)
        await gate.waitForRequests(1)
        let translation = try XCTUnwrap(model.selectedTarget)
        let generation = model.presentation.generation
        let oldResult = try XCTUnwrap(model.results.first)
        model.query = "house"
        model.query = "haus"
        XCTAssertTrue(oldTask.isCancelled)
        XCTAssertEqual(model.presentation.query, "haus")
        model.moveSelectionDown()
        XCTAssertNil(model.selectedTarget)
        XCTAssertFalse(model.confirmSelection())
        XCTAssertFalse(model.copyTarget(translation.id))
        XCTAssertFalse(model.lookUpSelectedWord())
        await model.searchTask?.value
        await gate.waitForRequests(2)
        gate.releaseFirst()
        await oldTask.value
        XCTAssertFalse(model.presentation.showsModeBar)
        gate.releaseAll()
        await model.wordInfoTask?.value
        XCTAssertFalse(model.copyTarget(translation.id))
        model.copyResult(oldResult, generation: generation)
        model.copyTranslation(0, of: oldResult, generation: generation)
        XCTAssertNil(board.string(forType: .string))
        XCTAssertFalse(model.selectMode(.synonyms, generation: generation))
        XCTAssertTrue(model.selectMode(.synonyms))
        let term = try XCTUnwrap(model.selectedTarget)
        model.query = "house"
        model.query = "haus"
        XCTAssertEqual(model.mode, .translations)
        XCTAssertFalse(model.presentation.showsModeBar)
        XCTAssertFalse(model.copyTarget(term.id))
        await model.searchTask?.value
        await gate.waitForRequests(1)
        gate.releaseAll()
        await model.wordInfoTask?.value
        XCTAssertTrue(model.selectMode(.synonyms))
        XCTAssertFalse(model.copyTarget(term.id))
        XCTAssertNil(board.string(forType: .string))
    }

    func testResetRejectsDelayedWordInfo() async throws {
        let gate = ScriptedSleeper()
        let model = try infoModel(InfoFake(gate: gate))
        model.query = "haus"
        await model.searchTask?.value
        let task = try XCTUnwrap(model.wordInfoTask)
        await gate.waitForRequests(1)
        model.reset()
        gate.releaseAll()
        await task.value
        XCTAssertTrue(task.isCancelled)
        XCTAssertNil(model.wordInfoTask)
        XCTAssertEqual(model.presentation, .empty)
    }

    func testFailureMissAndRelatedOnlyKeepOrdinaryTranslations() async throws {
        let model = try infoModel(InfoFake(fails: true))
        model.query = "haus"
        await model.searchTask?.value
        await model.wordInfoTask?.value
        XCTAssertFalse(model.presentation.showsModeBar)
        XCTAssertEqual(model.selectedTarget?.text, "house")
        let empty = try infoModel(InfoFake())
        empty.query = "house"
        await empty.searchTask?.value
        await empty.wordInfoTask?.value
        XCTAssertFalse(empty.presentation.showsModeBar)
        empty.query = "hau"
        await empty.searchTask?.value
        XCTAssertEqual(empty.phase, .results)
        XCTAssertNil(empty.wordInfoTask)
        XCTAssertFalse(empty.presentation.showsModeBar)
    }

    func testReturnMappingForTranslationsAndSynonyms() async throws {
        for action in ReturnAction.allCases {
            for synonyms in [false, true] {
                let board = NSPasteboard.withUniqueName()
                defer { board.releaseGlobally() }
                let model = try infoModel(InfoFake(), board: board)
                model.query = "haus"
                await model.searchTask?.value
                await model.wordInfoTask?.value
                if synonyms { XCTAssertTrue(model.selectMode(.synonyms)) }
                let word = try XCTUnwrap(model.selectedTarget?.text)
                XCTAssertEqual(model.confirmAction(command: action == .lookUp, returnAction: action), .copiedAndDismiss)
                XCTAssertEqual(board.string(forType: .string), word)
                let count = board.changeCount
                XCTAssertEqual(model.confirmAction(command: action == .copy, returnAction: action), .lookupStarted)
                XCTAssertEqual(model.query, word)
                XCTAssertEqual(board.changeCount, count)
                await model.searchTask?.value
                await model.wordInfoTask?.value
            }
        }
    }

    func testLookUpSelectedTranslationStartsLookupWithoutCopyAndKeepsReturnOpen() async throws {
        let board = NSPasteboard.withUniqueName()
        board.setString("untouched", forType: .string)
        let (model, sleeper) = try makeViewModel(pasteboard: board)
        model.query = "haus"
        await runSearch(on: model, sleeper: sleeper)
        let word = try XCTUnwrap(model.selectedTarget?.text)
        XCTAssertTrue(model.lookUpSelectedWord())
        XCTAssertEqual(model.query, word)
        XCTAssertNil(model.selectedTarget)
        XCTAssertFalse(model.lookUpSelectedWord(), "Repeated shortcut must not schedule duplicate work")
        XCTAssertEqual(model.confirmAction(), .lookupStarted)
        XCTAssertEqual(board.string(forType: .string), "untouched")
        await runSearch(on: model, sleeper: sleeper)
        XCTAssertEqual(model.presentation.query, word)
        XCTAssertEqual(board.string(forType: .string), "untouched")
    }

    func testLookUpSelectedWordRejectsRetainedRowsDuringTypingAndEmptySelection() async throws {
        let (model, sleeper) = try makeViewModel()
        XCTAssertFalse(model.lookUpSelectedWord())
        model.query = "haus"
        await runSearch(on: model, sleeper: sleeper)
        model.query = "new query"
        XCTAssertFalse(model.lookUpSelectedWord())
        XCTAssertEqual(model.query, "new query")
        await runSearch(on: model, sleeper: sleeper)
        XCTAssertFalse(model.lookUpSelectedWord())
    }

    func testLookUpSelectedSuggestionUsesExplicitSelectionWithoutCopy() async throws {
        let sleeper = ScriptedSleeper()
        let store = try DictionaryStore(databaseURL: fixtureURL)
        let page = suggestionPage
        let board = NSPasteboard.withUniqueName()
        board.setString("untouched", forType: .string)
        let model = LookupViewModel(store: store, pasteboard: board,
            sleep: { try await sleeper.sleepOnce($0) },
            lookup: { query in query == "hauss" ? page : await store.lookup(query) })
        model.query = "hauss"
        await runSearch(on: model, sleeper: sleeper)
        XCTAssertFalse(model.lookUpSelectedWord())
        model.moveSelectionDown()
        XCTAssertTrue(model.lookUpSelectedWord())
        XCTAssertEqual(model.query, "Haus")
        XCTAssertEqual(model.confirmAction(), .lookupStarted)
        XCTAssertEqual(board.string(forType: .string), "untouched")
        await runSearch(on: model, sleeper: sleeper)
        XCTAssertEqual(model.phase, .results)
        XCTAssertEqual(board.string(forType: .string), "untouched")
    }

    // MARK: - Explicit spelling actions

    private var suggestionPage: LookupPage {
        LookupPage(results: [], state: .noMatch, suggestions: [
            SpellingSuggestion(fold: "haus", headword: "Haus", lang: .german),
            SpellingSuggestion(fold: "house", headword: "house", lang: .english)
        ])
    }

    func testSuggestionReturnRequiresSelectionThenLooksUpWithoutCopyOrDismiss() async throws {
        let sleeper = ScriptedSleeper()
        let store = try DictionaryStore(databaseURL: fixtureURL)
        let page = suggestionPage
        let pasteboard = NSPasteboard.withUniqueName()
        pasteboard.setString("untouched", forType: .string)
        let model = LookupViewModel(store: store, pasteboard: pasteboard,
            sleep: { try await sleeper.sleepOnce($0) },
            lookup: { query in query == "hauss" ? page : await store.lookup(query) })
        model.query = "hauss"
        await runSearch(on: model, sleeper: sleeper)
        XCTAssertNil(model.selectedSuggestion)
        XCTAssertNil(model.selectedTarget)
        XCTAssertEqual(model.confirmAction(), .dismiss)
        model.moveSelectionDown()
        XCTAssertEqual(model.selectedSuggestion?.headword, "Haus")
        model.moveSelectionDown()
        XCTAssertEqual(model.selectedSuggestion?.headword, "house")
        model.moveSelectionUp()
        XCTAssertEqual(model.confirmAction(), .lookupStarted)
        XCTAssertEqual(model.query, "Haus")
        XCTAssertTrue(model.suggestions.isEmpty)
        XCTAssertEqual(model.confirmAction(), .lookupStarted, "Repeated Return while activation is pending keeps open")
        XCTAssertEqual(pasteboard.string(forType: .string), "untouched")
        await runSearch(on: model, sleeper: sleeper)
        XCTAssertEqual(model.phase, .results)
        XCTAssertEqual(model.confirmAction(command: true), .copiedAndDismiss)
        XCTAssertEqual(pasteboard.string(forType: .string), model.selectedTarget?.text)
        await sleeper.waitForRequests(1)
        model.panelDidHide()
        sleeper.releaseAll()
    }

    func testTypingInvalidatesSelectedAndCapturedSuggestionActionsImmediately() async throws {
        let sleeper = ScriptedSleeper()
        let page = suggestionPage
        let model = LookupViewModel(store: try DictionaryStore(databaseURL: fixtureURL),
            pasteboard: .withUniqueName(), sleep: { try await sleeper.sleepOnce($0) }, lookup: { _ in page })
        model.query = "hauss"
        await runSearch(on: model, sleeper: sleeper)
        let oldGeneration = model.suggestionGeneration
        model.moveSelectionUp()
        XCTAssertEqual(model.selectedSuggestion?.headword, "house")
        model.query = "haussx"
        XCTAssertTrue(model.suggestions.isEmpty)
        XCTAssertNil(model.selectedSuggestionID)
        XCTAssertFalse(model.activateSuggestion("haus", generation: oldGeneration))
        model.query = "hauss"
        await runSearch(on: model, sleeper: sleeper)
        XCTAssertFalse(model.activateSuggestion("haus", generation: oldGeneration), "Repeated query cannot revive old controls")
        XCTAssertTrue(model.activateSuggestion("house", generation: model.suggestionGeneration))
        XCTAssertEqual(model.query, "house")
        XCTAssertEqual(model.confirmAction(), .lookupStarted)
        model.reset()
        XCTAssertEqual(model.confirmAction(), .dismiss)
    }

    func testLateSuggestionCannotReplaceNewerNormalPageOrClearedQuery() async throws {
        for clear in [false, true] {
            let sleeper = ScriptedSleeper()
            let delayed = ScriptedSleeper()
            let store = try DictionaryStore(databaseURL: fixtureURL)
            let page = suggestionPage
            let model = LookupViewModel(store: store, pasteboard: .withUniqueName(),
                sleep: { try await sleeper.sleepOnce($0) }, lookup: { query in
                    if query == "hauss" {
                        try! await delayed.sleepOnce(.zero)
                        return page
                    }
                    return await store.lookup(query)
                })
            model.query = "hauss"
            let old = model.searchTask
            await sleeper.waitForRequests(1)
            sleeper.releaseAll()
            await delayed.waitForRequests(1)
            if clear { model.reset() } else {
                model.query = "house"
                await runSearch(on: model, sleeper: sleeper)
            }
            delayed.releaseAll()
            await old?.value
            XCTAssertTrue(model.suggestions.isEmpty)
            XCTAssertEqual(model.phase, clear ? .idle : .results)
            XCTAssertEqual(model.query, clear ? "" : "house")
        }
    }

    func testHiddenSuggestionsFinishAndRetainSelectionForReopen() async throws {
        let sleeper = ScriptedSleeper()
        let page = suggestionPage
        let model = LookupViewModel(store: try DictionaryStore(databaseURL: fixtureURL),
            pasteboard: .withUniqueName(), sleep: { try await sleeper.sleepOnce($0) }, lookup: { _ in page })
        model.query = "hauss"
        model.panelDidHide()
        await runSearch(on: model, sleeper: sleeper)
        model.moveSelectionDown()
        let generation = model.suggestionGeneration
        model.panelDidHide()
        XCTAssertEqual(model.query, "hauss")
        XCTAssertEqual(model.suggestions, page.suggestions)
        XCTAssertEqual(model.selectedSuggestion?.headword, "Haus")
        XCTAssertEqual(model.suggestionGeneration, generation)
        XCTAssertEqual(model.confirmAction(), .lookupStarted)
        model.reset()
        XCTAssertTrue(model.suggestions.isEmpty)
        XCTAssertNil(model.selectedSuggestion)
    }

    func testCancelledTransportNeverPublishesNoMatchOrSuggestions() async throws {
        let sleeper = ScriptedSleeper()
        let page = LookupPage(results: [], state: .noMatch, suggestions: suggestionPage.suggestions, isCancelled: true)
        let model = LookupViewModel(store: try DictionaryStore(databaseURL: fixtureURL),
            pasteboard: .withUniqueName(), sleep: { try await sleeper.sleepOnce($0) }, lookup: { _ in page })
        model.query = "hauss"
        await runSearch(on: model, sleeper: sleeper)
        XCTAssertEqual(model.phase, .idle)
        XCTAssertTrue(model.suggestions.isEmpty)
    }

    // MARK: - Initial & empty-input state

    func testInitialStateIsIdleWithNoResults() async throws {
        let pasteboard = NSPasteboard.withUniqueName()
        let (viewModel, _) = try makeViewModel(pasteboard: pasteboard)

        XCTAssertEqual(viewModel.phase, .idle)
        XCTAssertEqual(viewModel.query, "")
        XCTAssertTrue(viewModel.results.isEmpty)
        XCTAssertNil(viewModel.lastCopied)
    }

    func testEmptyAndWhitespaceInputStayIdleAndScheduleNothing() async throws {
        let pasteboard = NSPasteboard.withUniqueName()
        let (viewModel, sleeper) = try makeViewModel(pasteboard: pasteboard)

        for blank in ["", "   ", "\t"] {
            viewModel.query = blank
        }
        await Task.yield()

        XCTAssertEqual(viewModel.phase, .idle, "Blank input must stay in the start state, never no-match.")
        XCTAssertTrue(viewModel.results.isEmpty)
        XCTAssertEqual(sleeper.pendingCount, 0, "No debounce sleep may be requested for blank input.")
    }

    func testClearingInputReturnsToIdleAndDropsResults() async throws {
        let pasteboard = NSPasteboard.withUniqueName()
        let (viewModel, sleeper) = try makeViewModel(pasteboard: pasteboard)

        viewModel.query = "haus"
        await runSearch(on: viewModel, sleeper: sleeper)
        XCTAssertEqual(viewModel.phase, .results)

        viewModel.query = ""

        XCTAssertEqual(viewModel.phase, .idle)
        XCTAssertTrue(viewModel.results.isEmpty)
        XCTAssertEqual(sleeper.pendingCount, 0, "Clearing the field must not schedule a new search.")
    }

    // MARK: - Debounce

    func testLookupFiresOnlyAfterDebounceQuietPeriod() async throws {
        let pasteboard = NSPasteboard.withUniqueName()
        let (viewModel, sleeper) = try makeViewModel(pasteboard: pasteboard)

        viewModel.query = "haus"
        await sleeper.waitForRequests(1)

        // The debounce sleep is pending — nothing has been published yet.
        XCTAssertEqual(viewModel.phase, .idle)
        XCTAssertTrue(viewModel.results.isEmpty)
        XCTAssertEqual(sleeper.pendingDurations, [LookupViewModel.defaultDebounceInterval])

        sleeper.releaseAll()
        await viewModel.searchTask?.value

        XCTAssertEqual(viewModel.phase, .results)
        XCTAssertEqual(viewModel.results.map(\.headword), hausHeadwords)
    }

    func testRapidTypingPublishesOnlyFinalQueryResults() async throws {
        let pasteboard = NSPasteboard.withUniqueName()
        let (viewModel, sleeper) = try makeViewModel(pasteboard: pasteboard)

        // Four keystrokes without any quiet period between them: each one
        // cancels the previous pipeline task before it can fire.
        for query in ["h", "ha", "hau", "haus"] {
            viewModel.query = query
        }
        await sleeper.waitForRequests(1)

        // Only the final keystroke's task survived cancellation long enough
        // to request its debounce sleep (the view model checks cancellation
        // before sleeping), so exactly one lookup will run.
        XCTAssertEqual(sleeper.pendingCount, 1)
        XCTAssertEqual(sleeper.pendingDurations, [LookupViewModel.defaultDebounceInterval])

        sleeper.releaseAll()
        await viewModel.searchTask?.value

        XCTAssertEqual(viewModel.phase, .results)
        XCTAssertEqual(
            viewModel.results.map(\.headword),
            hausHeadwords,
            "Only the final query's page may be published."
        )
    }

    // MARK: - Stale-query cancellation (required proof)

    func testStaleInFlightLookupCannotOverwriteNewerResults() async throws {
        let pasteboard = NSPasteboard.withUniqueName()
        let (viewModel, sleeper) = try makeViewModel(pasteboard: pasteboard)

        // 1. The first query's debounce elapses and its lookup starts.
        viewModel.query = "haus"
        let staleTask = viewModel.searchTask
        await sleeper.waitForRequests(1)
        sleeper.releaseAll()
        // The woken task was enqueued on the main actor before this test
        // continuation, so one yield lets it run first and suspend inside
        // store.lookup("haus") — genuinely in flight, page not yet applied.
        await Task.yield()
        XCTAssertNotNil(staleTask)

        // 2. A new keystroke arrives while that lookup is in flight.
        viewModel.query = "house"

        // 3. The newer query's debounce elapses and it publishes.
        await sleeper.waitForRequests(1)
        sleeper.releaseAll()
        await viewModel.searchTask?.value
        XCTAssertEqual(viewModel.phase, .results)
        XCTAssertEqual(viewModel.results.map(\.headword), houseHeadwords)

        // 4. Only now does the cancelled stale lookup settle — its page
        //    exists and arrives late, but it must NOT overwrite the newer
        //    results.
        await staleTask?.value

        XCTAssertEqual(viewModel.phase, .results, "The stale page must never replace the newer state.")
        XCTAssertEqual(viewModel.results.map(\.headword), houseHeadwords)
    }

    func testResetDuringPendingDebounceCancelsSearch() async throws {
        let pasteboard = NSPasteboard.withUniqueName()
        let (viewModel, sleeper) = try makeViewModel(pasteboard: pasteboard)

        viewModel.query = "haus"
        let pendingTask = viewModel.searchTask
        await sleeper.waitForRequests(1)

        viewModel.reset()
        XCTAssertEqual(viewModel.query, "")
        XCTAssertEqual(viewModel.phase, .idle)
        XCTAssertTrue(viewModel.results.isEmpty)

        // Wake the cancelled debounce task: it must drop its search without
        // publishing anything.
        sleeper.releaseAll()
        await pendingTask?.value

        XCTAssertEqual(viewModel.phase, .idle)
        XCTAssertTrue(viewModel.results.isEmpty)
    }

    // MARK: - Retained search and two-stage Escape

    func testEscapeClearsAcceptedSearchThenRequestsDismissal() async throws {
        let (viewModel, sleeper) = try makeViewModel()
        viewModel.query = "haus"
        await runSearch(on: viewModel, sleeper: sleeper)
        viewModel.moveSelectionDown()
        viewModel.confirmSelection()

        XCTAssertEqual(viewModel.handleEscape(), .clearedQuery)
        XCTAssertEqual(viewModel.query, "")
        XCTAssertEqual(viewModel.phase, .idle)
        XCTAssertTrue(viewModel.results.isEmpty)
        XCTAssertEqual(viewModel.presentation, .empty)
        XCTAssertNil(viewModel.selectedTargetID)
        XCTAssertNil(viewModel.lastCopied)
        XCTAssertNil(viewModel.searchTask)
        XCTAssertNil(viewModel.confirmationTask)
        XCTAssertEqual(viewModel.handleEscape(), .dismissPanel)
        sleeper.releaseAll()
    }

    func testEscapeTreatsRawWhitespaceAsNonempty() throws {
        let (viewModel, sleeper) = try makeViewModel()
        for query in [" ", "  ", "\t", "\n"] {
            viewModel.query = query
            XCTAssertEqual(viewModel.handleEscape(), .clearedQuery)
            XCTAssertEqual(viewModel.query, "")
            XCTAssertEqual(viewModel.handleEscape(), .dismissPanel)
        }
        XCTAssertEqual(sleeper.pendingCount, 0)
    }

    func testHideRetainsSearchAndSelectionButCancelsCopyFeedback() async throws {
        let (viewModel, sleeper) = try makeViewModel()
        viewModel.query = "haus"
        await runSearch(on: viewModel, sleeper: sleeper)
        viewModel.moveSelectionDown()
        let accepted = viewModel.presentation
        let selected = viewModel.selectedTargetID
        viewModel.confirmSelection()
        await sleeper.waitForRequests(1)
        let confirmation = viewModel.confirmationTask

        viewModel.panelDidHide()
        XCTAssertEqual(viewModel.query, "haus")
        XCTAssertEqual(viewModel.phase, .results)
        XCTAssertEqual(viewModel.presentation, accepted)
        XCTAssertEqual(viewModel.selectedTargetID, selected)
        XCTAssertNotNil(viewModel.selectedTarget)
        XCTAssertNil(viewModel.lastCopied)
        XCTAssertNil(viewModel.confirmationTask)
        XCTAssertEqual(confirmation?.isCancelled, true)
        sleeper.releaseAll()
        await confirmation?.value
        XCTAssertNil(viewModel.lastCopied)
        XCTAssertEqual(viewModel.selectedTargetID, selected)
    }

    func testHideAllowsPendingCurrentSearchToFinish() async throws {
        let (viewModel, sleeper) = try makeViewModel()
        viewModel.query = "haus"
        let pending = viewModel.searchTask
        await sleeper.waitForRequests(1)
        viewModel.panelDidHide()
        XCTAssertEqual(pending?.isCancelled, false)
        sleeper.releaseAll()
        await pending?.value
        XCTAssertEqual(viewModel.query, "haus")
        XCTAssertEqual(viewModel.phase, .results)
        XCTAssertEqual(viewModel.results.map(\.headword), hausHeadwords)
        XCTAssertNotNil(viewModel.selectedTarget)
        XCTAssertNil(viewModel.lastCopied)
    }

    func testEscapeCancelsPendingDebounceWithoutPublishing() async throws {
        let (viewModel, sleeper) = try makeViewModel()
        viewModel.query = "haus"
        let pending = viewModel.searchTask
        await sleeper.waitForRequests(1)
        XCTAssertEqual(viewModel.handleEscape(), .clearedQuery)
        XCTAssertEqual(pending?.isCancelled, true)
        sleeper.releaseAll()
        await pending?.value
        XCTAssertEqual(viewModel.query, "")
        XCTAssertEqual(viewModel.phase, .idle)
        XCTAssertEqual(viewModel.presentation, .empty)
        XCTAssertNil(viewModel.selectedTarget)
    }

    func testEscapeRejectsDeterministicallyLateInFlightResult() async throws {
        let debounce = ScriptedSleeper()
        let inFlight = ScriptedSleeper()
        let store = try DictionaryStore(databaseURL: fixtureURL)
        let viewModel = LookupViewModel(
            store: store,
            pasteboard: .withUniqueName(),
            sleep: { try await debounce.sleepOnce($0) },
            lookup: { query in
                let page = await store.lookup(query)
                // Hold a real completed page at the lookup boundary, even
                // after cancellation, to prove the publish guard wins.
                try! await inFlight.sleepOnce(.zero)
                return page
            }
        )
        viewModel.query = "haus"
        let pending = viewModel.searchTask
        await debounce.waitForRequests(1)
        debounce.releaseAll()
        await inFlight.waitForRequests(1)
        viewModel.panelDidHide()
        XCTAssertEqual(pending?.isCancelled, false)
        XCTAssertEqual(viewModel.handleEscape(), .clearedQuery)
        inFlight.releaseAll()
        await pending?.value
        XCTAssertEqual(viewModel.query, "")
        XCTAssertEqual(viewModel.phase, .idle)
        XCTAssertEqual(viewModel.presentation, .empty)
        XCTAssertNil(viewModel.selectedTargetID)
        XCTAssertNil(viewModel.lastCopied)
    }

    func testHiddenOlderInFlightPageCannotReplaceNewerQuery() async throws {
        let debounce = ScriptedSleeper()
        let inFlight = ScriptedSleeper()
        let store = try DictionaryStore(databaseURL: fixtureURL)
        let viewModel = LookupViewModel(
            store: store,
            pasteboard: .withUniqueName(),
            sleep: { try await debounce.sleepOnce($0) },
            lookup: { query in
                let page = await store.lookup(query)
                if query == "haus" { try! await inFlight.sleepOnce(.zero) }
                return page
            }
        )
        viewModel.query = "haus"
        let stale = viewModel.searchTask
        await debounce.waitForRequests(1)
        debounce.releaseAll()
        await inFlight.waitForRequests(1)
        viewModel.panelDidHide()
        viewModel.query = "house"
        await runSearch(on: viewModel, sleeper: debounce)
        inFlight.releaseAll()
        await stale?.value
        XCTAssertEqual(viewModel.query, "house")
        XCTAssertEqual(viewModel.presentation.query, "house")
        XCTAssertEqual(viewModel.results.map(\.headword), houseHeadwords)
        XCTAssertNotNil(viewModel.selectedTarget)
    }

    func testFieldEditorConsumesEscapeAfterExactlyOneStateDecision() throws {
        let (viewModel, _) = try makeViewModel()
        let coordinator = SearchField.Coordinator(viewModel: viewModel)
        var decisions: [LookupViewModel.EscapeAction] = []
        coordinator.onEscape = { decisions.append(viewModel.handleEscape()) }
        let field = NSTextField()
        let editor = NSTextView()
        viewModel.query = " "

        XCTAssertTrue(coordinator.control(field, textView: editor,
                                          doCommandBy: #selector(NSResponder.cancelOperation(_:))))
        XCTAssertEqual(decisions, [.clearedQuery])
        XCTAssertEqual(viewModel.query, "")
        XCTAssertTrue(coordinator.control(field, textView: editor,
                                          doCommandBy: #selector(NSResponder.cancelOperation(_:))))
        XCTAssertEqual(decisions, [.clearedQuery, .dismissPanel])
    }

    // MARK: - No-match & database-unavailable states

    func testNoMatchSurfacesAsNoMatchPhase() async throws {
        let pasteboard = NSPasteboard.withUniqueName()
        let (viewModel, sleeper) = try makeViewModel(pasteboard: pasteboard)

        viewModel.query = "qqqqzzzz"
        await runSearch(on: viewModel, sleeper: sleeper)

        XCTAssertEqual(viewModel.phase, .noMatch)
        XCTAssertTrue(viewModel.results.isEmpty, "noMatch must never smuggle results along.")
    }

    func testUnavailableDatabaseSurfacesReasonDistinctFromNoMatch() async throws {
        let pasteboard = NSPasteboard.withUniqueName()
        let store = DictionaryStore(databaseURL: missingDatabaseURL)
        let (viewModel, sleeper) = try makeViewModel(store: store, pasteboard: pasteboard)

        viewModel.query = "haus"
        await runSearch(on: viewModel, sleeper: sleeper)

        guard case .databaseUnavailable(let reason) = viewModel.phase else {
            return XCTFail(
                "A missing DB must surface as .databaseUnavailable, never as no-match; got \(viewModel.phase)."
            )
        }
        XCTAssertFalse(reason.isEmpty, "The error state must carry the store's diagnostic reason.")
        XCTAssertTrue(viewModel.results.isEmpty)
    }

    // MARK: - Copy

    func testCopyWholeResultWritesToInjectedPasteboardAndFadesFeedback() async throws {
        let pasteboard = NSPasteboard.withUniqueName()
        let (viewModel, sleeper) = try makeViewModel(pasteboard: pasteboard)

        viewModel.query = "haus"
        await runSearch(on: viewModel, sleeper: sleeper)
        let haus = try XCTUnwrap(viewModel.results.first)

        viewModel.copyResult(haus, generation: viewModel.presentation.generation)
        let confirmation = viewModel.confirmationTask

        XCTAssertEqual(
            pasteboard.string(forType: .string),
            "Haus: house | home | household | family | shell | bod"
        )
        XCTAssertEqual(viewModel.lastCopied, CopyTarget(resultID: haus.id, translationIndex: nil))

        // The confirmation fades once its delay elapses.
        await sleeper.waitForRequests(1)
        sleeper.releaseAll()
        await confirmation?.value

        XCTAssertNil(viewModel.lastCopied)
    }

    func testCopySingleTranslationWritesJustThatTranslation() async throws {
        let pasteboard = NSPasteboard.withUniqueName()
        let (viewModel, sleeper) = try makeViewModel(pasteboard: pasteboard)

        viewModel.query = "haus"
        await runSearch(on: viewModel, sleeper: sleeper)
        let haus = try XCTUnwrap(viewModel.results.first)

        viewModel.copyTranslation(1, of: haus, generation: viewModel.presentation.generation)
        let confirmation = viewModel.confirmationTask

        XCTAssertEqual(pasteboard.string(forType: .string), "home")
        XCTAssertEqual(viewModel.lastCopied, CopyTarget(resultID: haus.id, translationIndex: 1))

        // Housekeeping: let the confirmation task finish so nothing dangles.
        await sleeper.waitForRequests(1)
        sleeper.releaseAll()
        await confirmation?.value
    }

    func testNewCopySupersedesOldConfirmationFeedback() async throws {
        let pasteboard = NSPasteboard.withUniqueName()
        let (viewModel, sleeper) = try makeViewModel(pasteboard: pasteboard)

        viewModel.query = "haus"
        await runSearch(on: viewModel, sleeper: sleeper)
        let haus = try XCTUnwrap(viewModel.results.first, "Fixture 'haus' page must have a first row.")

        // First copy and its confirmation delay starts ticking.
        viewModel.copyTranslation(0, of: haus, generation: viewModel.presentation.generation)
        await sleeper.waitForRequests(1)
        let staleConfirmation = viewModel.confirmationTask

        // A second copy supersedes the first one's confirmation.
        viewModel.copyResult(haus, generation: viewModel.presentation.generation)
        XCTAssertEqual(
            viewModel.lastCopied,
            CopyTarget(resultID: haus.id, translationIndex: nil),
            "The newer copy must own the feedback immediately."
        )

        // Let the OLD (cancelled) confirmation's delay elapse first: it must
        // not clear the newer feedback.
        sleeper.releaseFirst()
        await staleConfirmation?.value
        XCTAssertEqual(
            viewModel.lastCopied,
            CopyTarget(resultID: haus.id, translationIndex: nil),
            "A cancelled confirmation must not clear the newer copy's feedback."
        )

        // Then let the active confirmation elapse: feedback fades.
        await sleeper.waitForRequests(1)
        sleeper.releaseAll()
        await viewModel.confirmationTask?.value
        XCTAssertNil(viewModel.lastCopied)
    }

    // MARK: - Keyboard selection (wave 6)

    func testColumnsPreserveTranslationAndRespectEditing() async throws {
        let (model, sleeper) = try makeViewModel()
        model.query = "haus"
        await runSearch(on: model, sleeper: sleeper)
        XCTAssertFalse(model.switchColumn(toHeadwords: true))
        model.moveSelectionDown()
        let second = try XCTUnwrap(model.selectedTargetID)
        XCTAssertEqual(second.translationIndex, 1)
        XCTAssertTrue(model.switchColumn(toHeadwords: true))
        XCTAssertEqual(model.selectedTarget?.text, "Haus")
        XCTAssertTrue(model.switchColumn(toHeadwords: false))
        XCTAssertEqual(model.selectedTargetID, second)
        XCTAssertTrue(model.switchColumn(toHeadwords: true))
        for word in hausHeadwords {
            XCTAssertEqual(model.selectedTarget?.text, word)
            model.moveSelectionDown()
        }
        XCTAssertEqual(model.selectedTarget?.text, hausHeadwords.last)
        model.moveSelectionUp()
        XCTAssertTrue(model.switchColumn(toHeadwords: false))
        XCTAssertEqual(model.selectedTargetID?.resultID, model.results[3].id)
        XCTAssertEqual(model.selectedTargetID?.translationIndex, 0)
        model.resumeEditing()
        XCTAssertFalse(model.switchColumn(toHeadwords: true))
    }

    func testOriginalUsesReturnPreferenceAndRejectsStaleClicks() async throws {
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        let (model, sleeper) = try makeViewModel(pasteboard: board)
        model.query = "haus"
        await runSearch(on: model, sleeper: sleeper)
        let word = model.presentation.headwords[2]
        model.selectTarget(word.id)
        XCTAssertEqual(model.footerAction, .copyAndLookUp("Bauernhaus"))
        XCTAssertEqual(model.confirmAction(command: true), .copiedAndDismiss)
        XCTAssertEqual(board.string(forType: .string), "Bauernhaus")
        XCTAssertEqual(model.confirmAction(returnAction: .copy), .copiedAndDismiss)
        XCTAssertEqual(model.confirmAction(command: true, returnAction: .copy), .lookupStarted)
        XCTAssertEqual(model.query, "Bauernhaus")
        model.selectTarget(word.id)
        XCTAssertNil(model.selectedTarget)
        model.reset()
        sleeper.releaseAll()
    }

    func testSelectionTraversesEveryTranslationAndClamps() async throws {
        let (viewModel, sleeper) = try makeViewModel()

        viewModel.query = "haus"
        await runSearch(on: viewModel, sleeper: sleeper)

        XCTAssertEqual(viewModel.selectedTargetID, viewModel.presentation.selectableTargets.first?.id)

        for target in viewModel.presentation.selectableTargets {
            XCTAssertEqual(viewModel.selectedTarget, target)
            viewModel.moveSelectionDown()
        }
        // Way past the end: clamps at the last target, never wraps.
        for _ in 0..<(viewModel.presentation.selectableTargets.count + 3) { viewModel.moveSelectionDown() }
        XCTAssertEqual(viewModel.selectedTargetID, viewModel.presentation.selectableTargets.last?.id)

        // Way past the top: clamps at the first row.
        for _ in 0..<(viewModel.presentation.selectableTargets.count + 3) { viewModel.moveSelectionUp() }
        XCTAssertEqual(viewModel.selectedTargetID, viewModel.presentation.selectableTargets.first?.id)
    }

    func testSelectionResetsWhenNewResultsLand() async throws {
        let (viewModel, sleeper) = try makeViewModel()

        viewModel.query = "haus"
        await runSearch(on: viewModel, sleeper: sleeper)
        viewModel.moveSelectionDown()
        viewModel.moveSelectionDown()

        // A new page (different query, different results) restarts at the top.
        viewModel.query = "house"
        await runSearch(on: viewModel, sleeper: sleeper)
        XCTAssertEqual(viewModel.selectedTargetID, viewModel.presentation.selectableTargets.first?.id)
    }

    func testConfirmSelectionCopiesSecondTranslationOfSameEntry() async throws {
        let pasteboard = NSPasteboard.withUniqueName()
        let (viewModel, sleeper) = try makeViewModel(pasteboard: pasteboard)

        viewModel.query = "haus"
        await runSearch(on: viewModel, sleeper: sleeper)
        viewModel.moveSelectionDown()
        let selected = try XCTUnwrap(
            viewModel.results.first { $0.id == viewModel.selectedTargetID?.resultID }
        )
        let expected = selected.translations[1]

        XCTAssertTrue(viewModel.confirmSelection())

        XCTAssertEqual(pasteboard.string(forType: .string), expected)
        XCTAssertEqual(
            viewModel.lastCopied,
            CopyTarget(resultID: selected.id, translationIndex: 1)
        )
    }

    func testConfirmWithNoResultsIsNoOp() async throws {
        let pasteboard = NSPasteboard.withUniqueName()
        let (viewModel, _) = try makeViewModel(pasteboard: pasteboard)

        XCTAssertFalse(viewModel.confirmSelection())

        XCTAssertNil(pasteboard.string(forType: .string))
        XCTAssertNil(viewModel.lastCopied)
    }

    func testResetClearsSelection() async throws {
        let (viewModel, sleeper) = try makeViewModel()

        viewModel.query = "haus"
        await runSearch(on: viewModel, sleeper: sleeper)
        viewModel.moveSelectionDown()
        XCTAssertNotNil(viewModel.selectedTargetID)

        viewModel.reset()

        XCTAssertNil(viewModel.selectedTargetID)
    }

    func testAcceptedPageGroupingSurvivesPendingQueryReplacement() async throws {
        let (viewModel, sleeper) = try makeViewModel()
        viewModel.query = "haus"
        await runSearch(on: viewModel, sleeper: sleeper)
        XCTAssertEqual(viewModel.presentation.exactEntries.map(\.result.headword), ["Haus"])
        let accepted = viewModel.presentation
        viewModel.query = "house"
        XCTAssertEqual(viewModel.presentation, accepted)
        await runSearch(on: viewModel, sleeper: sleeper)
        XCTAssertEqual(viewModel.presentation.query, "house")
        XCTAssertEqual(viewModel.presentation.exactEntries.map(\.result.headword), ["house"])
        XCTAssertEqual(viewModel.selectedTarget, viewModel.presentation.selectableTargets.first)
    }

    func testQueryReplacementClearsFeedbackBeforeDebounceAndRejectsOldTargetAfterPage() async throws {
        let pasteboard = NSPasteboard.withUniqueName()
        let (viewModel, sleeper) = try makeViewModel(pasteboard: pasteboard)
        viewModel.query = "haus"
        await runSearch(on: viewModel, sleeper: sleeper)
        let oldTarget = try XCTUnwrap(viewModel.selectedTarget)
        viewModel.confirmSelection()
        await sleeper.waitForRequests(1)
        let staleConfirmation = viewModel.confirmationTask
        viewModel.query = "house"
        XCTAssertNil(viewModel.lastCopied)
        sleeper.releaseFirst()
        await staleConfirmation?.value
        await runSearch(on: viewModel, sleeper: sleeper)
        viewModel.copyTarget(oldTarget.id)
        XCTAssertNil(viewModel.lastCopied)
        XCTAssertEqual(pasteboard.string(forType: .string), oldTarget.text)
    }

    func testClearRemovesActionableSelectionAndFeedback() async throws {
        let pasteboard = NSPasteboard.withUniqueName()
        let (viewModel, sleeper) = try makeViewModel(pasteboard: pasteboard)
        viewModel.query = "haus"
        await runSearch(on: viewModel, sleeper: sleeper)
        viewModel.confirmSelection()
        let copied = pasteboard.string(forType: .string)
        viewModel.query = " "
        XCTAssertNil(viewModel.selectedTarget)
        XCTAssertNil(viewModel.selectedTargetID)
        XCTAssertNil(viewModel.lastCopied)
        XCTAssertTrue(viewModel.presentation.selectableTargets.isEmpty)
        viewModel.confirmSelection()
        XCTAssertEqual(pasteboard.string(forType: .string), copied)
        sleeper.releaseAll()
    }

    func testSelectingTextDoesNotCopyAndCopyActionSelectsItsTarget() async throws {
        let pasteboard = NSPasteboard.withUniqueName()
        let (viewModel, sleeper) = try makeViewModel(pasteboard: pasteboard)
        viewModel.query = "haus"
        await runSearch(on: viewModel, sleeper: sleeper)
        let targets = viewModel.presentation.selectableTargets
        viewModel.selectTarget(targets[1].id)
        XCTAssertEqual(viewModel.selectedTarget, targets[1])
        XCTAssertNil(pasteboard.string(forType: .string))
        viewModel.copyTarget(targets[2].id)
        XCTAssertEqual(viewModel.selectedTarget, targets[2])
        XCTAssertEqual(pasteboard.string(forType: .string), targets[2].text)
        XCTAssertEqual(viewModel.lastCopied, CopyTarget(resultID: targets[2].id.resultID, translationIndex: 2))
        viewModel.reset()
        sleeper.releaseAll()
    }

    // MARK: - Reset

    func testResetClearsEverything() async throws {
        let pasteboard = NSPasteboard.withUniqueName()
        let (viewModel, sleeper) = try makeViewModel(pasteboard: pasteboard)

        viewModel.query = "haus"
        await runSearch(on: viewModel, sleeper: sleeper)
        let haus = try XCTUnwrap(viewModel.results.first)
        viewModel.copyTranslation(0, of: haus, generation: viewModel.presentation.generation)

        viewModel.reset()

        XCTAssertEqual(viewModel.query, "")
        XCTAssertEqual(viewModel.phase, .idle)
        XCTAssertTrue(viewModel.results.isEmpty)
        XCTAssertNil(viewModel.lastCopied)

        // Wake anything still suspended (a cancelled confirmation, if it had
        // started): a cancelled task must never resurrect state.
        sleeper.releaseAll()
        await Task.yield()

        XCTAssertEqual(viewModel.phase, .idle)
        XCTAssertTrue(viewModel.results.isEmpty)
    }
}

// MARK: - ScriptedSleeper (private test helper)

/// Deterministic, manually-released stand-in for `Task.sleep`: every request
/// suspends until the test releases it (FIFO order), so the debounce and
/// confirmation timelines are fully under the test's control. The class is
/// thread-safe because the closure runs inside the view model's tasks, not
/// on the test's main actor.
private final class ScriptedSleeper: @unchecked Sendable {

    private struct Request {
        let duration: Duration
        let continuation: CheckedContinuation<Void, Error>
    }

    private struct Waiter {
        let threshold: Int
        let continuation: CheckedContinuation<Void, Never>
    }

    private let lock = NSLock()
    private var pending: [Request] = []
    private var waiters: [Waiter] = []

    /// The `sleep` closure to inject into the view model.
    func sleepOnce(_ duration: Duration) async throws {
        try await withCheckedThrowingContinuation { continuation in
            let readyWaiters: [Waiter]
            lock.lock()
            pending.append(Request(duration: duration, continuation: continuation))
            readyWaiters = waiters.filter { $0.threshold <= pending.count }
            waiters.removeAll { $0.threshold <= pending.count }
            lock.unlock()
            readyWaiters.forEach { $0.continuation.resume() }
        }
    }

    /// Suspends until at least `count` sleep requests are pending.
    func waitForRequests(_ count: Int) async {
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            lock.lock()
            if pending.count >= count {
                lock.unlock()
                continuation.resume()
                return
            }
            waiters.append(Waiter(threshold: count, continuation: continuation))
            lock.unlock()
        }
    }

    /// Releases every pending sleep at once.
    func releaseAll() {
        lock.lock()
        let requests = pending
        pending = []
        lock.unlock()
        requests.forEach { $0.continuation.resume() }
    }

    /// Releases only the oldest pending sleep (FIFO).
    func releaseFirst() {
        lock.lock()
        let request = pending.isEmpty ? nil : pending.removeFirst()
        lock.unlock()
        request?.continuation.resume()
    }

    var pendingCount: Int {
        lock.withLock { pending.count }
    }

    var pendingDurations: [Duration] {
        lock.withLock { pending.map(\.duration) }
    }
}
