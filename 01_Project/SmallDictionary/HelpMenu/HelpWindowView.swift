// Adapted from appHELP's window and grouped sidebar.
import AppKit
import SwiftUI

struct HelpWindowView: View {
    let model: HelpViewModel
    let searchField: NSSearchField

    var body: some View {
        if model.isEmpty {
            ContentUnavailableView("Help is unavailable", systemImage: "questionmark.circle",
                description: Text("Reinstall æsh to restore the Help topics."))
        } else {
            HStack(spacing: 0) {
                VStack(spacing: 0) {
                    HelpSearchField(field: searchField, model: model)
                        .padding(12)
                    HelpSidebarView(model: model)
                }
                .frame(width: 238)
                Divider()
                Group {
                    if model.hasNoSearchResults {
                        ContentUnavailableView.search(text: model.searchText)
                    } else if let topic = model.selectedTopic {
                        HelpDetailView(topic: topic, query: model.searchText)
                    } else {
                        ContentUnavailableView("Select a topic", systemImage: "sidebar.left")
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
    }
}

private struct HelpSidebarView: View {
    @Bindable var model: HelpViewModel

    var body: some View {
        let hits = model.searchHits
        List(selection: $model.selection) {
            ForEach(model.filteredGroups) { group in
                if group.name.isEmpty {
                    rows(group, hits: hits)
                } else {
                    Section(group.name) { rows(group, hits: hits) }
                }
            }
        }
        .listStyle(.sidebar)
        .accessibilityLabel("Help topics")
    }

    private func rows(_ group: HelpTopicGroup, hits: [HelpSearchHit]) -> some View {
        ForEach(group.topics) { topic in
            VStack(alignment: .leading, spacing: 2) {
                if let hit = hits.first(where: { $0.id == topic.id }) {
                    Text(hit.highlightedTitle)
                    if let snippet = hit.snippet {
                        Text(snippet)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                    }
                } else {
                    Text(topic.title)
                }
            }
            .padding(.vertical, 3)
            .tag(topic.id)
        }
    }
}

private struct HelpSearchField: NSViewRepresentable {
    let field: NSSearchField
    let model: HelpViewModel

    func makeCoordinator() -> Coordinator { Coordinator(model: model) }

    func makeNSView(context: Context) -> NSSearchField {
        field.placeholderString = "Search Help"
        field.setAccessibilityLabel("Search Help")
        field.sendsSearchStringImmediately = true
        field.delegate = context.coordinator
        field.target = context.coordinator
        field.action = #selector(Coordinator.search(_:))
        return field
    }

    func updateNSView(_ field: NSSearchField, context: Context) {}

    @MainActor
    final class Coordinator: NSObject, NSSearchFieldDelegate {
        let model: HelpViewModel

        init(model: HelpViewModel) { self.model = model }

        @objc func search(_ sender: NSSearchField) {
            model.searchText = sender.stringValue
            model.reconcileSelectionWithFilter()
        }

        func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
            guard !textView.hasMarkedText() else { return false }
            let step: Int
            switch selector {
            case #selector(NSResponder.moveDown(_:)): step = 1
            case #selector(NSResponder.moveUp(_:)): step = -1
            default: return false
            }
            let topics = model.filteredTopics
            guard !topics.isEmpty else { return true }
            let current = topics.firstIndex { $0.id == model.selection }
            let index = current.map { min(max(0, $0 + step), topics.count - 1) } ?? 0
            model.selection = topics[index].id
            return true
        }
    }
}
