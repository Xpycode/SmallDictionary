import AppKit
import SwiftUI

struct PersonalEditorRequest {
    let entry: PersonalDictionaryEntry
    let isSaved: Bool
}

extension LookupViewModel {
    private var selectedDictionaryResult: LookupResult? {
        guard mode == .translations, let id = selectedTarget?.id else { return nil }
        return results.first { $0.id == id.resultID }
    }

    var addPersonalRequest: PersonalEditorRequest {
        let result = browsingResults ? selectedDictionaryResult : nil
        let exact = presentation.query == query ? presentation.exactEntries.first?.result : nil
        let headword = result?.headword ?? exact?.headword ?? trimmedQuery
        return PersonalEditorRequest(entry: PersonalDictionaryEntry(
            language: result?.lang ?? exact?.lang ?? .german, headword: headword, translation: ""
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

/// A pull-down menu keeps the lookup panel usable at its compact width.
struct PersonalDictionaryActions: NSViewRepresentable {
    let addTitle: String
    let canEdit: Bool
    let onAdd: () -> Void
    let onEdit: () -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeNSView(context: Context) -> NSPopUpButton {
        let button = NSPopUpButton(frame: .zero, pullsDown: true)
        button.isBordered = false
        (button.cell as? NSPopUpButtonCell)?.arrowPosition = .noArrow
        button.toolTip = "Personal Dictionary"
        button.setAccessibilityLabel("Personal Dictionary")
        button.addItem(withTitle: "")
        button.item(at: 0)?.image = NSImage(systemSymbolName: "book.closed", accessibilityDescription: nil)
        button.imagePosition = .imageOnly
        button.menu?.autoenablesItems = false
        button.menu?.addItem(withTitle: addTitle, action: #selector(Coordinator.add), keyEquivalent: "n").target = context.coordinator
        button.menu?.addItem(withTitle: "Edit translation…", action: #selector(Coordinator.edit), keyEquivalent: "e").target = context.coordinator
        return button
    }

    func updateNSView(_ button: NSPopUpButton, context: Context) {
        context.coordinator.actions = self
        button.item(at: 1)?.title = addTitle
        button.item(at: 2)?.isHidden = !canEdit
    }

    @MainActor final class Coordinator: NSObject {
        var actions: PersonalDictionaryActions
        init(_ actions: PersonalDictionaryActions) { self.actions = actions }
        @objc func add() { actions.onAdd() }
        @objc func edit() { actions.onEdit() }
    }
}
