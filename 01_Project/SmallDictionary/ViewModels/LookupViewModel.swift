import AppKit
import Foundation
import os

// MARK: - LookupResult identity

extension LookupResult: Identifiable {
    /// Stable row identity for SwiftUI lists. The store already deduplicates
    /// (language, headword) pairs across its query tiers, so this pair is
    /// unique within a page.
    var id: String { "\(lang.rawValue)/\(headword)" }
}

enum ReturnAction: String, CaseIterable {
    case lookUp, copy

    var alternate: Self { self == .lookUp ? .copy : .lookUp }
    var title: String { self == .lookUp ? "Look up" : "Copy and close" }
}

// MARK: - LookupViewModel

/// View model for the lookup panel: owns the query text, the debounced search
/// pipeline, the published lookup state, and copy-to-pasteboard.
///
/// Search pipeline: every query change first cancels the previous pipeline
/// task — whether it is still waiting out its debounce or already awaiting
/// `DictionaryStore.lookup` — and then schedules a fresh one. The task
/// re-checks cancellation immediately before publishing, and that check plus
/// the write are a single synchronous main-actor section, so a slow stale
/// lookup can never overwrite the results of a newer query.
///
/// Determinism: the debounce and the copy-confirmation delay both go through
/// one injectable `sleep` closure. Tests pass a scripted sleeper so no test
/// ever really sleeps; production uses `Task.sleep(for:)`.
@MainActor @Observable
final class LookupViewModel {

    // MARK: - Published state

    /// Current search text, fed live from the search field.
    private var searchText = ""
    var query: String {
        get { searchText }
        set {
            guard newValue != searchText else { return }
            history.resetChain()
            searchText = newValue
            refreshLookup()
        }
    }

    /// What the results area should show. `.idle` covers both "panel just
    /// opened" and "the user cleared the field" — no lookup ever runs for it.
    private(set) var personalDictionaryWarning: String?
    private(set) var phase: Phase = .idle

    /// Rows to display while `phase == .results`; empty in every other phase.
    private(set) var results: [LookupResult] = []

    private(set) var presentation: LookupPresentation = .empty
    private(set) var selectedTargetID: LookupPresentation.TargetID? {
        // Back queues its anchor after restoring selection. A subsequent
        // selection before layout takes precedence over that scroll request.
        didSet { restoration = nil }
    }
    // Keep the last accepted page visible while a new query is pending.
    private(set) var displayedSuggestions: [SpellingSuggestion] = []
    var suggestions: [SpellingSuggestion] {
        presentation.generation == suggestionGeneration ? displayedSuggestions : []
    }
    private(set) var selectedSuggestionID: String?
    private(set) var suggestionGeneration: UInt64 = 0
    private(set) var browsingResults = false
    private var preferredSynonymColumn: Int?
    private var lastTranslation: LookupPresentation.TargetID?

    // MARK: - Session navigation

    private var history = LookupHistory()
    private var pendingBack: LookupHistory.Page?
    private(set) var selectedRecent: String?
    var recents: [String] { history.recents }
    var canGoBack: Bool { history.backDestination != nil && !history.isNavigating }

    @ObservationIgnored var captureAnchor: ((LookupPresentation) -> LookupHistory.Anchor?)?
    @ObservationIgnored private var restoration: LookupHistory.Anchor?

    /// Called by the scroll view after laying out a specific version of the page.
    func takeRestoration(for page: LookupPresentation) -> LookupHistory.Anchor? {
        guard hasCurrentResults, page.generation == suggestionGeneration, page.mode == mode else { return nil }
        defer { restoration = nil }
        return restoration
    }

    private func moveRecentSelection(down: Bool) {
        guard query.isEmpty, !recents.isEmpty else { return }
        if let selectedRecent, let current = recents.firstIndex(of: selectedRecent) {
            let next = current + (down ? 1 : -1)
            if recents.indices.contains(next) { self.selectedRecent = recents[next] }
        } else if down {
            selectedRecent = recents.first
        }
    }

    func clearRecents() {
        selectedRecent = nil
        pendingBack = nil
        restoration = nil
        history.clear()
    }

    @discardableResult
    func goBack() -> Bool {
        guard canGoBack, let page = history.backDestination else { return false }
        return navigate(to: page.query, action: .back)
    }

    @discardableResult
    func recall(_ spelling: String) -> Bool {
        guard query.isEmpty, selectedRecent != nil, recents.contains(spelling) else { return false }
        return navigate(to: spelling, action: .fresh)
    }

    private func navigate(to spelling: String, action: LookupHistory.Action) -> Bool {
        guard history.stage(action, query: spelling, generation: suggestionGeneration &+ 1) else { return false }
        if case .back = action { pendingBack = history.backDestination }
        searchText = spelling
        scheduleLookup()
        return true
    }

    private func settleNavigation() {
        guard history.isNavigating else { return }
        defer { pendingBack = nil }
        let committed = history.finish(query: query, generation: presentation.generation,
                                       success: phase == .results && !results.isEmpty)
        guard committed, let page = pendingBack else { return }
        presentation.selectMode(page.mode)
        selectedTargetID = page.selection?.resolve(in: presentation) ?? presentation.selectableTargets.first?.id
        if mode == page.mode { restoration = page.anchor }
    }

    private func cancelNavigation(generation: UInt64) {
        guard generation == suggestionGeneration else { return }
        pendingBack = nil
        history.cancel()
    }

    // MARK: - Feedback and tasks

    /// Which item was copied last, for inline "Copied" feedback. Clears itself
    /// after `copyConfirmationInterval`.
    private(set) var lastCopied: CopyTarget?

    // Test seams: the latest scheduled pipeline tasks. Internal (not private)
    // so unit tests can await their completion deterministically.
    private(set) var searchTask: Task<Void, Never>?
    private(set) var wordInfoTask: Task<Void, Never>?
    private(set) var confirmationTask: Task<Void, Never>?

    // MARK: - Configuration

    /// Quiet time after the last keystroke before the lookup fires.
    static let defaultDebounceInterval: Duration = .milliseconds(50)

    /// How long the "Copied" confirmation stays visible.
    static let copyConfirmationInterval: Duration = .milliseconds(1500)

    private static let logger = Logger(
        subsystem: "com.lucesumbrarum.SmallDictionary",
        category: "LookupViewModel"
    )

    private let lookup: @Sendable (String) async -> LookupPage
    private let wordInfoProvider: (any WordInfoProviding)?
    private let pasteboard: NSPasteboard
    private let debounceInterval: Duration
    private let sleep: @Sendable (_ duration: Duration) async throws -> Void

    // MARK: - Init

    /// - Parameters:
    ///   - store: Lookup engine. The app passes the bundled-database store;
    ///     tests pass a fixture-backed one.
    ///   - pasteboard: Copy destination. Production uses the general
    ///     pasteboard; tests MUST pass a private pasteboard so they never
    ///     touch the user's real clipboard.
    ///   - debounceInterval: Keystroke quiet time before a lookup fires.
    ///   - lookup: Optional lookup dependency for deterministic in-flight tests.
    ///     Production always uses the supplied dictionary store.
    ///   - sleep: Cancellable suspension used for the debounce and the
    ///     "Copied" fade-out. Injected by tests; defaults to `Task.sleep`.
    init(
        store: DictionaryStore,
        wordInfoProvider: (any WordInfoProviding)? = nil,
        pasteboard: NSPasteboard = .general,
        debounceInterval: Duration = LookupViewModel.defaultDebounceInterval,
        sleep: @escaping @Sendable (_ duration: Duration) async throws -> Void = { try await Task.sleep(for: $0) },
        lookup: (@Sendable (String) async -> LookupPage)? = nil
    ) {
        self.lookup = lookup ?? { await store.lookup($0) }
        self.wordInfoProvider = wordInfoProvider
        self.pasteboard = pasteboard
        self.debounceInterval = debounceInterval
        self.sleep = sleep
    }

    // MARK: - Derived state

    /// The query with surrounding whitespace removed — the string the UI
    /// echoes back in "no matches" copy.
    var trimmedQuery: String {
        query.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    // MARK: - Query pipeline

    @ObservationIgnored private var lastSavedMissGeneration: UInt64?

    func refreshAfterMissSave(_ miss: PersonalMiss, entry: PersonalDictionaryEntry) {
        guard lastSavedMissGeneration != miss.generation else { return }
        lastSavedMissGeneration = miss.generation
        if currentMiss == miss {
            if entry.headword == trimmedQuery {
                refreshLookup()
            } else {
                query = entry.headword
            }
            return
        }

        // Control-Tab can leave a different search visible or in flight. A
        // matching page may already have read the store before the save.
        let variants = Fold.queryVariants(for: trimmedQuery)
        func matches(_ word: String) -> Bool {
            let folded = Fold.fold(word)
            return variants.contains { folded.hasPrefix($0) }
        }
        guard matches(entry.headword) || (entry.showInReverse && matches(entry.translation)) else { return }
        history.retryPending(generation: suggestionGeneration &+ 1)
        scheduleLookup()
    }

    /// Editor refreshes keep the existing chain but never complete a pending step.
    func refreshLookup() {
        cancelNavigation(generation: suggestionGeneration)
        scheduleLookup()
    }

    private func scheduleLookup() {
        selectedRecent = nil
        restoration = nil
        resumeEditing()
        lastTranslation = nil

        // A new keystroke immediately cancels the previous pipeline — whether
        // that task is still in its debounce sleep or already mid-lookup.
        searchTask?.cancel()
        searchTask = nil
        wordInfoTask?.cancel()
        wordInfoTask = nil
        // Keep the displayed page intact during typing. Its generation prevents stale actions.
        clearCopyFeedback()
        suggestionGeneration &+= 1
        selectedSuggestionID = nil

        guard !trimmedQuery.isEmpty else {
            personalDictionaryWarning = nil
            displayedSuggestions = []
            results = []
            presentation = .empty
            selectedTargetID = nil
            phase = .idle
            return
        }

        let searchedQuery = query
        let generation = suggestionGeneration
        searchTask = Task { [weak self] in
            guard let self, !Task.isCancelled else { return }
            do {
                try await self.sleep(self.debounceInterval)
            } catch is CancellationError {
                self.cancelNavigation(generation: generation)
                return  // superseded by a newer keystroke — expected, not an error
            } catch {
                self.cancelNavigation(generation: generation)
                Self.logger.error("Debounce scheduler failed: \(String(describing: error))")
                return
            }
            guard !Task.isCancelled else { return }
            let page = await self.lookup(searchedQuery)
            // Stale page: a newer keystroke cancelled this task while the
            // lookup was in flight and owns the display now. This check and
            // the apply below are one synchronous main-actor section, so no
            // new keystroke can slip in between them.
            guard !Task.isCancelled else { return }
            guard self.query == searchedQuery, self.suggestionGeneration == generation else { return }
            guard !page.isCancelled else {
                self.cancelNavigation(generation: generation)
                return
            }
            self.preparePage(page, query: searchedQuery, generation: generation)
        }
    }

    private func preparePage(_ page: LookupPage, query: String, generation: UInt64) {
        let next = LookupPresentation(query: query, results: page.results, generation: generation)
        let keys = next.exactKeys
        guard page.state == .results, let wordInfoProvider, !keys.isEmpty else {
            apply(page, presentation: next)
            return
        }

        // First lookup can show translations immediately. When replacing visible results,
        // publish the new rows and their mode bar together to avoid a second layout pass.
        let replacingResults = phase == .results
        if !replacingResults { apply(page, presentation: next, waitingForInfo: true) }
        wordInfoTask = Task { [weak self] in
            guard !Task.isCancelled else { return }
            let records: [WordInfo]
            do {
                records = try await wordInfoProvider.wordInfo(for: keys)
            } catch {
                guard !Task.isCancelled else { return }
                Self.logger.error("Supplemental word information unavailable.")
                records = []
            }
            guard !Task.isCancelled, let self, self.suggestionGeneration == generation else { return }
            if replacingResults {
                var ready = next
                ready.setWordInfo(records)
                self.apply(page, presentation: ready)
            } else {
                self.presentation.setWordInfo(records)
                self.settleNavigation()
            }
        }
    }

    private func apply(_ page: LookupPage, presentation next: LookupPresentation, waitingForInfo: Bool = false) {
        clearCopyFeedback()
        personalDictionaryWarning = page.personalDictionaryWarning
        displayedSuggestions = page.state == .noMatch && page.results.isEmpty ? page.suggestions : []
        selectedSuggestionID = nil
        results = page.results
        presentation = next
        selectedTargetID = presentation.selectableTargets.first?.id
        switch page.state {
        case .results: phase = .results
        case .noMatch: phase = .noMatch
        case .databaseUnavailable: phase = .databaseUnavailable
        }
        if !waitingForInfo || pendingBack?.mode != .synonyms { settleNavigation() }
    }

    // Retained translation rows during debounce are display-only, even for A → B → A.
    private var hasCurrentResults: Bool {
        phase == .results && !results.isEmpty && !history.isNavigating && presentation.generation == suggestionGeneration
    }

    var mode: LookupPresentation.Mode { presentation.mode }

    /// Native controls pass their captured page generation. Keyboard events use the current page.
    @discardableResult
    func selectMode(_ mode: LookupPresentation.Mode, generation: UInt64? = nil) -> Bool {
        guard hasCurrentResults, presentation.canSwitchModes, presentation.isEnabled(mode),
              generation == nil || generation == presentation.generation else { return false }
        guard mode != self.mode else { return true }
        clearCopyFeedback()
        resumeEditing()
        lastTranslation = nil
        restoration = nil
        presentation.selectMode(mode)
        selectedTargetID = presentation.selectableTargets.first?.id
        return true
    }

    @discardableResult
    func cycleMode(backwards: Bool = false) -> Bool {
        guard presentation.canSwitchModes else { return false }
        let enabled = LookupPresentation.Mode.allCases.filter { presentation.isEnabled($0) }
        guard let index = enabled.firstIndex(of: mode) else { return false }
        let step = backwards ? enabled.count - 1 : 1
        return selectMode(enabled[(index + step) % enabled.count])
    }

    enum FooterAction: Equatable {
        case copyAndLookUp(String)
        case lookUpSuggestion(String)
        case selectSuggestion
        case close
    }

    var footerAction: FooterAction {
        if let suggestion = selectedSuggestion { return .lookUpSuggestion(suggestion.headword) }
        if !displayedSuggestions.isEmpty { return .selectSuggestion }
        if let target = selectedTarget { return .copyAndLookUp(target.text) }
        return .close
    }

    // MARK: - Copy

    /// Copies a whole result ("Haus: house | home | …", or the bare headword
    /// when the row has no translations) and shows "Copied" feedback.
    func copyResult(_ result: LookupResult, generation: UInt64) {
        guard generation == presentation.generation else { return }
        guard hasCurrentResults, mode == .translations, results.contains(result) else { return }
        let text = result.translations.isEmpty
            ? result.headword
            : "\(result.headword): \(result.translations.joined(separator: " | "))"
        copy(text: text, target: CopyTarget(resultID: result.id, translationIndex: nil))
    }

    // MARK: - Translation selection

    var selectedTarget: LookupPresentation.Target? {
        guard hasCurrentResults else { return nil }
        return presentation.column(for: selectedTargetID).first { $0.id == selectedTargetID }
    }

    func selectTarget(_ id: LookupPresentation.TargetID) {
        guard hasCurrentResults, presentation.column(for: id).contains(where: { $0.id == id }) else { return }
        preferredSynonymColumn = nil
        browsingResults = true
        selectedTargetID = id
        if !id.isHeadword { lastTranslation = id }
    }

    func resumeEditing() {
        browsingResults = false
        preferredSynonymColumn = nil
    }

    func moveHorizontally(left: Bool) -> Bool {
        guard mode == .synonyms else { return switchColumn(toHeadwords: left) }
        guard hasCurrentResults else { return false }
        let words = presentation.selectableTargets
        guard let index = words.firstIndex(where: { $0.id == selectedTargetID }) else { return false }
        preferredSynonymColumn = nil
        let next = index + (left ? -1 : 1)
        if words.indices.contains(next) { selectedTargetID = words[next].id }
        return true
    }

    /// The initial highlight supports Return without taking arrows from the editor.
    func switchColumn(toHeadwords: Bool) -> Bool {
        guard browsingResults, hasCurrentResults, mode == .translations,
              let current = selectedTargetID else { return false }
        guard current.isHeadword != toHeadwords else { return true }
        if toHeadwords {
            lastTranslation = current
            selectedTargetID = presentation.headwords.first { $0.id.resultID == current.resultID }?.id
        } else if let lastTranslation, lastTranslation.resultID == current.resultID {
            selectedTargetID = lastTranslation
        } else {
            selectedTargetID = presentation.selectableTargets.first { $0.id.resultID == current.resultID }?.id
        }
        return true
    }

    func moveSelectionDown(width: CGFloat = PanelPresentation.panelWidth) { moveSelection(by: 1, width: width) }
    func moveSelectionUp(width: CGFloat = PanelPresentation.panelWidth) { moveSelection(by: -1, width: width) }

    private func moveSelection(by offset: Int, width: CGFloat) {
        if query.isEmpty {
            moveRecentSelection(down: offset > 0)
            return
        }
        if phase == .noMatch, !suggestions.isEmpty {
            let index: Int
            if let current = suggestions.firstIndex(where: { $0.id == selectedSuggestionID }) {
                index = min(max(current + offset, 0), suggestions.count - 1)
            } else {
                index = offset > 0 ? 0 : suggestions.count - 1
            }
            selectedSuggestionID = suggestions[index].id
            return
        }
        guard hasCurrentResults else { return }
        if mode == .synonyms {
            let rows = PanelPresentation.layout(presentation, width: width).synonymRows
            guard let id = selectedTargetID,
                  let row = rows.firstIndex(where: { $0.contains(id) }),
                  let column = rows[row].firstIndex(of: id),
                  rows.indices.contains(row + offset) else { return }
            let next = rows[row + offset]
            let preferred = preferredSynonymColumn ?? column
            preferredSynonymColumn = preferred
            selectedTargetID = next[min(preferred, next.count - 1)]
            return
        }
        let targets = presentation.column(for: selectedTargetID)
        guard !targets.isEmpty else { return }
        browsingResults = true
        let current = targets.firstIndex { $0.id == selectedTargetID } ?? 0
        selectedTargetID = targets[min(max(current + offset, 0), targets.count - 1)].id
    }

    var selectedSuggestion: SpellingSuggestion? {
        guard phase == .noMatch else { return nil }
        return suggestions.first { $0.id == selectedSuggestionID }
    }

    enum ConfirmationOutcome: Equatable {
        case lookupStarted
        case copiedAndDismiss
        case dismiss
        case ignored
        case copyFailed
    }

    /// The single Return decision consumed by AppDelegate and deterministic tests.
    func confirmAction(command: Bool = false, returnAction: ReturnAction = .lookUp) -> ConfirmationOutcome {
        if history.isNavigating { return .lookupStarted }
        if let selectedRecent { return recall(selectedRecent) ? .lookupStarted : .ignored }
        if let suggestion = selectedSuggestion {
            return activateSuggestion(suggestion.id, generation: suggestionGeneration) ? .lookupStarted : .dismiss
        }
        guard selectedTarget != nil else { return command ? .ignored : .dismiss }
        if (command ? returnAction.alternate : returnAction) == .lookUp {
            return lookUpSelectedWord() ? .lookupStarted : .ignored
        }
        return confirmSelection() ? .copiedAndDismiss : .copyFailed
    }

    /// Follows the selected visible word without copying or closing.
    @discardableResult
    func lookUpSelectedWord() -> Bool {
        guard !history.isNavigating else { return false }
        if let suggestion = selectedSuggestion {
            return activateSuggestion(suggestion.id, generation: suggestionGeneration)
        }
        // Retained translation rows may still be visible during a new query's debounce.
        guard presentation.query == query, let target = selectedTarget,
              !target.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              target.text != query else { return false }
        let source = LookupHistory.Page(query: query, mode: mode,
            selection: LookupHistory.Location.capture(target.id, in: presentation),
            anchor: captureAnchor?(presentation))
        history.record(query)
        guard navigate(to: target.text, action: .follow(source)) else { return false }
        results = []
        presentation = .empty
        selectedTargetID = nil
        phase = .idle
        return true
    }

    /// Captured generation rejects old native controls, including a repeated query.
    @discardableResult
    func activateSuggestion(_ id: String, generation: UInt64) -> Bool {
        guard generation == suggestionGeneration, phase == .noMatch,
              let suggestion = suggestions.first(where: { $0.id == id }),
              suggestion.headword != query else { return false }
        return navigate(to: suggestion.headword, action: .fresh)
    }

    @discardableResult
    func confirmSelection() -> Bool {
        guard let selectedTarget else { return false }
        return copyTarget(selectedTarget.id)
    }

    /// Copy and highlight always identify the same target. Reject stale controls.
    @discardableResult
    func copyTarget(_ id: LookupPresentation.TargetID) -> Bool {
        guard hasCurrentResults,
              let target = presentation.column(for: id).first(where: { $0.id == id }) else { return false }
        selectedTargetID = id
        var feedback = CopyTarget(resultID: id.resultID, translationIndex: id.translationIndex)
        if case .term = id { feedback.termID = id }
        return copy(text: target.text, target: feedback)
    }

    /// Copies a single translation of a result and shows "Copied" feedback.
    func copyTranslation(_ index: Int, of result: LookupResult, generation: UInt64) {
        guard generation == presentation.generation else { return }
        guard result.translations.indices.contains(index) else {
            Self.logger.error("Copy requested for an unavailable translation index.")
            return
        }
        guard results.contains(result) else { return }
        copyTarget(.translation(resultID: result.id, index: index, generation: generation))
    }

    @discardableResult
    private func copy(text: String, target: CopyTarget) -> Bool {
        clearCopyFeedback()
        pasteboard.clearContents()
        guard pasteboard.setString(text, forType: .string) else {
            lastCopied = nil
            Self.logger.error("Could not write to the pasteboard.")
            return false
        }
        history.record(query)
        lastCopied = target

        // A fresh copy supersedes any pending fade-out of the previous one.
        confirmationTask?.cancel()
        confirmationTask = Task { [weak self] in
            guard let self, !Task.isCancelled else { return }
            do {
                try await self.sleep(Self.copyConfirmationInterval)
            } catch is CancellationError {
                return  // a newer copy superseded this confirmation — keep its feedback
            } catch {
                Self.logger.error("Confirmation scheduler failed: \(String(describing: error))")
                return
            }
            guard !Task.isCancelled else { return }
            self.lastCopied = nil
        }
        return true
    }

    private func clearCopyFeedback() {
        confirmationTask?.cancel()
        confirmationTask = nil
        lastCopied = nil
    }

    // MARK: - Panel lifecycle

    /// All hide routes retain the search in memory. An outstanding current
    /// lookup may still finish; only the transient copy confirmation expires.
    func panelDidHide() {
        if hasCurrentResults { history.record(query) }
        selectedRecent = nil
        resumeEditing()
        clearCopyFeedback()
    }

    enum EscapeAction: Equatable {
        case closedRecents
        case clearedQuery
        case dismissPanel
    }

    /// Shared decision for AppKit's field editor and SwiftUI's fallback.
    /// Inspect raw input: whitespace still takes one Escape to clear.
    @discardableResult
    func handleEscape() -> EscapeAction {
        if selectedRecent != nil {
            selectedRecent = nil
            return .closedRecents
        }
        guard !query.isEmpty else { return .dismissPanel }
        reset()
        return .clearedQuery
    }

    // MARK: - Reset

    /// Clears query, results, copy feedback and pending work. Used by the
    /// first Escape, never by ordinary hide/show cycles.
    func reset() {
        history.resetChain()
        searchText = ""
        scheduleLookup()
    }

    // MARK: - Phase

    /// What the results area should show.
    enum Phase: Equatable, Sendable {
        /// No usable query — the panel just opened or the field was cleared.
        case idle
        /// The last completed lookup produced at least one result.
        case results
        /// The lookup ran against a healthy database but matched nothing.
        case noMatch
        /// The database is missing, unreadable or corrupt. Never render this
        /// as "no results" — it is an infrastructure error.
        case databaseUnavailable
    }

    // MARK: - CopyTarget

    /// Identifies what was copied, for inline "Copied" feedback: the result
    /// row plus, for single-translation copies, which translation line.
    struct CopyTarget: Equatable, Sendable {
        let resultID: String
        /// Index into the result's translations; nil means the whole result.
        let translationIndex: Int?
        var termID: LookupPresentation.TargetID?
    }
}
