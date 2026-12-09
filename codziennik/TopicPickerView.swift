import SwiftUI

/// Wybór tematu dla jednego z trzech bloków: 100 tematów w kategoriach, z wyszukiwarką.
struct TopicPickerView: View {
    let selected: [String]
    let slot: Int
    let style: BoardStyle
    let onPick: (String) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var query = ""

    private let catalog = TopicCatalog.shared

    var body: some View {
        NavigationStack {
            List {
                if query.isEmpty {
                    ForEach(catalog.categories) { category in
                        let topics = catalog.topics(in: category.id)
                        Section {
                            ForEach(topics) { topicRow($0) }
                        } header: {
                            HStack {
                                Text(category.title)
                                Spacer()
                                Text(L10n.tr("topics.count", topics.count))
                            }
                            .font(style.type.font(size: 13, weight: .semibold))
                        }
                    }
                } else {
                    let results = catalog.search(query)
                    if results.isEmpty {
                        Text(L10n.tr("topics.noResults"))
                            .font(style.type.font(size: 15))
                            .listRowBackground(style.paper)
                    }
                    ForEach(results) { topicRow($0) }
                }
            }
            .scrollContentBackground(.hidden)
            .background(style.paper)
            .searchable(text: $query, prompt: Text(L10n.tr("topics.search")))
            .navigationTitle(L10n.tr("topics.title", slot + 1))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(L10n.tr("done")) { dismiss() }
                }
            }
        }
        .foregroundStyle(style.ink)
        .tint(style.ink)
        .environment(\.locale, L10n.locale)
    }

    private func topicRow(_ topic: Topic) -> some View {
        let slotOfTopic = selected.firstIndex(of: topic.id)
        return Button {
            onPick(topic.id)
            dismiss()
        } label: {
            HStack {
                Text(topic.title)
                    .font(style.type.font(size: 16, weight: slotOfTopic == slot ? .semibold : .regular))
                Spacer()
                if let slotOfTopic {
                    Text("\(slotOfTopic + 1)")
                        .font(style.type.font(size: 13, weight: .semibold))
                        .frame(width: 24, height: 24)
                        .overlay(Circle().strokeBorder(style.ink.opacity(0.6), lineWidth: 1))
                        .accessibilityLabel(L10n.tr("topics.inSlot", slotOfTopic + 1))
                }
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .listRowBackground(style.ink.opacity(0.05))
    }
}
