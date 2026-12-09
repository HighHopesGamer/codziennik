import SwiftUI

/// Pierwsze uruchomienie: użytkownik wybiera dokładnie trzy tematy (lista w kategoriach + wyszukiwarka).
struct OnboardingView: View {
    let style: BoardStyle
    let onDone: ([String]) -> Void

    @State private var selected: [String] = []
    @State private var query = ""

    private let catalog = TopicCatalog.shared
    private let limit = BoardSettings.slotCount

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Text(L10n.tr("onboarding.subtitle"))
                        .font(style.type.font(size: 15))
                        .listRowBackground(Color.clear)
                }
                if query.isEmpty {
                    ForEach(catalog.categories) { category in
                        let topics = catalog.topics(in: category.id)
                        Section {
                            ForEach(topics) { row($0) }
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
                    ForEach(results) { row($0) }
                }
            }
            .scrollContentBackground(.hidden)
            .background(style.paper)
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always),
                        prompt: Text(L10n.tr("topics.search")))
            .navigationTitle(L10n.tr("onboarding.title"))
            .safeAreaInset(edge: .bottom) { footer }
        }
        .foregroundStyle(style.ink)
        .tint(style.ink)
        .environment(\.locale, L10n.locale)
        .interactiveDismissDisabled()
    }

    private var footer: some View {
        VStack(spacing: 10) {
            Text(L10n.tr("onboarding.progress", selected.count))
                .font(style.type.font(size: 14))
                .opacity(0.8)
            Button {
                onDone(selected)
            } label: {
                Text(L10n.tr("onboarding.start"))
                    .font(style.type.font(size: 17, weight: .semibold))
                    .frame(maxWidth: 420)
                    .padding(.vertical, 14)
                    .background {
                        RoundedRectangle(cornerRadius: 14).fill(style.paper)
                        RoundedRectangle(cornerRadius: 14).fill(style.ink.opacity(selected.count == limit ? 1 : 0.3))
                    }
                    .foregroundStyle(style.paper)
            }
            .buttonStyle(.plain)
            .disabled(selected.count != limit)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity)
        .background(style.paper.ignoresSafeArea(edges: .bottom))
        .overlay(alignment: .top) { Rectangle().fill(style.ink.opacity(0.12)).frame(height: 1) }
    }

    private func row(_ topic: Topic) -> some View {
        let position = selected.firstIndex(of: topic.id)
        let full = selected.count >= limit
        return Button {
            if let position {
                selected.remove(at: position)
            } else if !full {
                selected.append(topic.id)
                query = ""
            }
        } label: {
            HStack {
                Text(topic.title)
                    .font(style.type.font(size: 16, weight: position != nil ? .semibold : .regular))
                    .opacity(position == nil && full ? 0.4 : 1)
                Spacer()
                if let position {
                    Text("\(position + 1)")
                        .font(style.type.font(size: 13, weight: .semibold))
                        .frame(width: 24, height: 24)
                        .overlay(Circle().strokeBorder(style.ink.opacity(0.6), lineWidth: 1))
                        .accessibilityLabel(L10n.tr("topics.inSlot", position + 1))
                }
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .listRowBackground(style.ink.opacity(position != nil ? 0.10 : 0.05))
        .accessibilityAddTraits(position != nil ? .isSelected : [])
    }
}
