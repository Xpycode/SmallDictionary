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
    var query: String = "" {
        didSet { queryDidChange(from: oldValue) }
    }

    /// What the results area should show. `.idle` covers both "panel just
    /// opened" and "the user cleared the field" — no lookup ever runs for it.
    private(set) var phase: Phase = .idle

    /// Rows to display while `phase == .results`; empty in every other phase.
    private(set) var results: [LookupResult] = []

    private(set) var presentation: LookupPresentation = .empty
    private(set) var selectedTargetID: LookupPresentation.TargetID?

    /// Which item was copied last, for inline "Copied" feedback. Clears itself
    /// after `copyConfirmationInterval`.
    private(set) var lastCopied: CopyTarget?

    // Test seams: the latest scheduled pipeline tasks. Internal (not private)
    // so unit tests can await their completion deterministically.
    private(set) var searchTask: Task<Void, Never>?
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

    private let store: DictionaryStore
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
    ///   - sleep: Cancellable suspension used for the debounce and the
    ///     "Copied" fade-out. Injected by tests; defaults to `Task.sleep`.
    init(
        store: DictionaryStore,
        pasteboard: NSPasteboard = .general,
        debounceInterval: Duration = LookupViewModel.defaultDebounceInterval,
        sleep: @escaping @Sendable (_ duration: Duration) async throws -> Void = { try await Task.sleep(for: $0) }
    ) {
        self.store = store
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

    private func queryDidChange(from oldValue: String) {
        guard query != oldValue else { return }

        // A new keystroke immediately cancels the previous pipeline — whether
        // that task is still in its debounce sleep or already mid-lookup.
        searchTask?.cancel()
        searchTask = nil
        clearCopyFeedback()

        guard !trimmedQuery.isEmpty else {
            results = []
            presentation = .empty
            selectedTargetID = nil
            phase = .idle
            return
        }

        let searchedQuery = query
        searchTask = Task { [weak self] in
            guard let self, !Task.isCancelled else { return }
            do {
                try await self.sleep(self.debounceInterval)
            } catch is CancellationError {
                return  // superseded by a newer keystroke — expected, not an error
            } catch {
                Self.logger.error("Debounce scheduler failed: \(String(describing: error))")
                return
            }
            guard !Task.isCancelled else { return }
            let page = await self.store.lookup(searchedQuery)
            // Stale page: a newer keystroke cancelled this task while the
            // lookup was in flight and owns the display now. This check and
            // the apply below are one synchronous main-actor section, so no
            // new keystroke can slip in between them.
            guard !Task.isCancelled else { return }
            self.apply(page, query: searchedQuery)
        }
    }

    private func apply(_ page: LookupPage, query: String) {
        clearCopyFeedback()
        results = page.results
        presentation = LookupPresentation(query: query, results: page.results)
        selectedTargetID = presentation.selectableTargets.first?.id
        switch page.state {
        case .results:
            phase = .results
        case .noMatch:
            phase = .noMatch
        case .databaseUnavailable(let reason):
            phase = .databaseUnavailable(reason: reason)
        }
    }

    // MARK: - Copy

    /// Copies a whole result ("Haus: house | home | …", or the bare headword
    /// when the row has no translations) and shows "Copied" feedback.
    func copyResult(_ result: LookupResult) {
        let text = result.translations.isEmpty
            ? result.headword
            : "\(result.headword): \(result.translations.joined(separator: " | "))"
        copy(text: text, target: CopyTarget(resultID: result.id, translationIndex: nil))
    }

    // MARK: - Translation selection

    var selectedTarget: LookupPresentation.Target? {
        guard phase == .results else { return nil }
        return presentation.selectableTargets.first { $0.id == selectedTargetID }
    }

    func selectTarget(_ id: LookupPresentation.TargetID) {
        guard phase == .results, presentation.selectableTargets.contains(where: { $0.id == id }) else { return }
        selectedTargetID = id
    }

    func moveSelectionDown() { moveSelection(by: 1) }
    func moveSelectionUp() { moveSelection(by: -1) }

    private func moveSelection(by offset: Int) {
        let targets = presentation.selectableTargets
        guard phase == .results, !targets.isEmpty else { return }
        let current = targets.firstIndex { $0.id == selectedTargetID } ?? 0
        selectedTargetID = targets[min(max(current + offset, 0), targets.count - 1)].id
    }

    func confirmSelection() {
        guard let selectedTarget else { return }
        copyTarget(selectedTarget.id)
    }

    /// Copy and highlight always identify the same target. Reject stale controls.
    func copyTarget(_ id: LookupPresentation.TargetID) {
        guard phase == .results,
              let target = presentation.selectableTargets.first(where: { $0.id == id }) else { return }
        selectedTargetID = id
        copy(text: target.text, target: CopyTarget(resultID: id.resultID, translationIndex: id.translationIndex))
    }

    /// Copies a single translation of a result and shows "Copied" feedback.
    func copyTranslation(_ index: Int, of result: LookupResult) {
        guard result.translations.indices.contains(index) else {
            Self.logger.error("Copy requested for translation \(index) of '\(result.headword)' (\(result.translations.count) translations).")
            return
        }
        copyTarget(LookupPresentation.TargetID(resultID: result.id, translationIndex: index))
    }

    private func copy(text: String, target: CopyTarget) {
        clearCopyFeedback()
        pasteboard.clearContents()
        guard pasteboard.setString(text, forType: .string) else {
            lastCopied = nil
            Self.logger.error("Could not write to the pasteboard.")
            return
        }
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
    }

    private func clearCopyFeedback() {
        confirmationTask?.cancel()
        confirmationTask = nil
        lastCopied = nil
    }

    // MARK: - Reset

    /// Clears everything: query, results, copy feedback and any pending
    /// search or confirmation task. Wave 4 calls this when the panel is
    /// re-summoned (e.g. from `LookupPanelController.onDismiss`).
    func reset() {
        // Cancel first so a pending search can never race the clears below.
        searchTask?.cancel()
        searchTask = nil
        confirmationTask?.cancel()
        confirmationTask = nil
        lastCopied = nil
        selectedTargetID = nil
        presentation = .empty
        results = []
        phase = .idle
        query = ""  // its didSet re-runs the empty-input branch; idempotent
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
        case databaseUnavailable(reason: String)
    }

    // MARK: - CopyTarget

    /// Identifies what was copied, for inline "Copied" feedback: the result
    /// row plus, for single-translation copies, which translation line.
    struct CopyTarget: Equatable, Sendable {
        let resultID: String
        /// Index into the result's translations; nil means the whole result.
        let translationIndex: Int?
    }
}
