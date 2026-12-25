import AppKit
import SwiftUI

enum PersonalDictionaryShortcut {
    static func matches(_ event: NSEvent) -> Bool {
        event.keyCode == 48 &&
            event.modifierFlags.intersection([.command, .option, .control, .shift]) == .control
    }
}

struct PersonalMiss: Equatable {
    let spelling: String
    let generation: UInt64
}

struct PersonalEditorRequest {
    let entry: PersonalDictionaryEntry
    let isSaved: Bool
    let miss: PersonalMiss?

    init(entry: PersonalDictionaryEntry, isSaved: Bool, miss: PersonalMiss? = nil) {
        self.entry = entry
        self.isSaved = isSaved
        self.miss = miss
    }
}

extension LookupViewModel {
    var displayedMiss: PersonalMiss? {
        guard phase == .noMatch, results.isEmpty, personalDictionaryWarning == nil else { return nil }
        let spelling = presentation.query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !Fold.fold(spelling).isEmpty else { return nil }
        return PersonalMiss(spelling: spelling, generation: presentation.generation)
    }

    var currentMiss: PersonalMiss? {
        guard presentation.generation == suggestionGeneration, presentation.query == query else { return nil }
        return displayedMiss
    }

    func requestForMiss(_ miss: PersonalMiss) -> PersonalEditorRequest? {
        guard currentMiss == miss else { return nil }
        let draft = PersonalDictionaryEntry(language: .german, headword: miss.spelling, translation: "", showInReverse: true)
        return PersonalEditorRequest(entry: draft, isSaved: false, miss: miss)
    }

    func refreshAfterMissSave(_ miss: PersonalMiss, entry: PersonalDictionaryEntry) {
        guard currentMiss == miss else {
            // Control-Tab can leave another lookup active. Never switch its spelling.
            if currentMiss != nil, trimmedQuery == entry.headword || (entry.showInReverse && trimmedQuery == entry.translation) {
                refreshLookup()
            }
            return
        }
        if entry.headword == trimmedQuery {
            refreshLookup()
        } else {
            query = entry.headword
        }
    }

    private var selectedDictionaryResult: LookupResult? {
        guard mode == .translations, let id = selectedTarget?.id else { return nil }
        return results.first { $0.id == id.resultID }
    }

    var addPersonalRequest: PersonalEditorRequest {
        let result = browsingResults ? selectedDictionaryResult : nil
        let exact = presentation.query == query ? presentation.exactEntries.first?.result : nil
        let headword = result?.headword ?? exact?.headword ?? trimmedQuery
        return PersonalEditorRequest(entry: PersonalDictionaryEntry(
            language: result?.lang ?? exact?.lang ?? .german, headword: headword, translation: "", showInReverse: true
        ), isSaved: false)
    }

    var editPersonalRequest: PersonalEditorRequest? {
        guard let result = selectedDictionaryResult,
              let index = selectedTarget?.id.translationIndex,
              result.translations.indices.contains(index) else { return nil }
        let translation = result.translations[index]
        if let saved = result.personalEntries[translation] {
            return PersonalEditorRequest(entry: saved, isSaved: true)
        }
        let original = PersonalDictionaryOriginal(language: result.lang, headword: result.headword,
                                                  translation: translation)
        return PersonalEditorRequest(entry: PersonalDictionaryEntry(language: result.lang,
            headword: result.headword, translation: translation, original: original), isSaved: false)
    }
}

struct PersonalDictionaryActions: NSViewRepresentable {
    let open: () -> Void
    func makeCoordinator() -> Coordinator { Coordinator(open) }
    func makeNSView(context: Context) -> NSButton {
        let button = NSButton(title: "", target: context.coordinator, action: #selector(Coordinator.clicked))
        button.image = NSImage(systemSymbolName: "book.closed", accessibilityDescription: "Personal Dictionary")
        button.imagePosition = .imageOnly
        button.isBordered = false
        button.toolTip = "Personal Dictionary (Control-Tab)"
        button.setAccessibilityLabel("Personal Dictionary")
        return button
    }
    func updateNSView(_ button: NSButton, context: Context) { context.coordinator.open = open }
    @MainActor final class Coordinator: NSObject {
        var open: () -> Void
        init(_ open: @escaping () -> Void) { self.open = open }
        @objc func clicked() { open() }
    }
}
