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

    /// Index into `results` of the keyboard-highlighted row. Clamped, never
    /// wrapping; reset to the top whenever a new page of results lands.
    private(set) var selectedIndex: Int = 0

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

        guard !trimmedQuery.isEmpty else {
            results = []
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
            self.apply(page)
        }
    }

    private func apply(_ page: LookupPage) {
        results = page.results
        selectedIndex = 0  // every new page starts with the top row highlighted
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

    // MARK: - Keyboard selection
    //
    // The panel's arrow keys move a highlight through `results`; Return copies
    // the highlighted row's first translation. Selection is view-model state
    // (not @State) so the move/confirm logic is unit-testable headlessly.

    /// Identity of the keyboard-highlighted row, for row highlighting and
    /// scroll anchoring. Nil while there is nothing to select.
    var selectedResultID: String? {
        guard phase == .results, results.indices.contains(selectedIndex) else { return nil }
        return results[selectedIndex].id
    }

    /// Moves the highlight one row down (clamped at the last row).
    func moveSelectionDown() {
        guard !results.isEmpty else { return }
        selectedIndex = min(selectedIndex + 1, results.count - 1)
    }

    /// Moves the highlight one row up (clamped at the first row).
    func moveSelectionUp() {
        guard !results.isEmpty else { return }
        selectedIndex = max(selectedIndex - 1, 0)
    }

    /// Return key on the highlighted row: copies its first translation, or
    /// the whole result when the row has no translations.
    func confirmSelection() {
        guard phase == .results, results.indices.contains(selectedIndex) else { return }
        let result = results[selectedIndex]
        if result.translations.isEmpty {
            copyResult(result)
        } else {
            copyTranslation(0, of: result)
        }
    }

    /// Copies a single translation of a result and shows "Copied" feedback.
    func copyTranslation(_ index: Int, of result: LookupResult) {
        guard result.translations.indices.contains(index) else {
            Self.logger.error("Copy requested for translation \(index) of '\(result.headword)' (\(result.translations.count) translations).")
            return
        }
        copy(text: result.translations[index], target: CopyTarget(resultID: result.id, translationIndex: index))
    }

    private func copy(text: String, target: CopyTarget) {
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
        selectedIndex = 0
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
