import Foundation

nonisolated struct LocalizedName: Codable, Hashable, Sendable {
    let pl: String
    let en: String
    let de: String

    func value(for code: String) -> String {
        switch code {
        case "en": return en
        case "de": return de
        default: return pl
        }
    }
}

nonisolated struct Topic: Codable, Hashable, Identifiable, Sendable {
    let id: String
    let category: String
    let name: LocalizedName
    /// Synonimy dla wyszukiwarki (np. „pepper” → Okazje i promocje).
    var aliases: [String]? = nil

    var title: String { name.value(for: L10n.code) }
}

nonisolated struct TopicCategory: Codable, Hashable, Identifiable, Sendable {
    let id: String
    let name: LocalizedName

    var title: String { name.value(for: L10n.code) }
}

/// Katalog 100 tematów – kopia `server/app/catalog.py` (generowana: `python3 -m app.catalog ../Shared/Topics.json`).
nonisolated struct TopicCatalog: Codable, Sendable {
    let categories: [TopicCategory]
    let topics: [Topic]

    private final class BundleToken {}

    static let shared: TopicCatalog = {
        guard let url = Bundle(for: BundleToken.self).url(forResource: "Topics", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let catalog = try? JSONDecoder().decode(TopicCatalog.self, from: data) else {
            return TopicCatalog(categories: [], topics: [])
        }
        return catalog
    }()

    func topic(_ id: String) -> Topic? { topics.first { $0.id == id } }

    func topics(in category: String) -> [Topic] { topics.filter { $0.category == category } }

    /// Wyszukiwanie po nazwie we wszystkich językach, bez polskich znaków i wielkości liter.
    func search(_ query: String) -> [Topic] {
        let q = Self.fold(query)
        guard !q.isEmpty else { return topics }
        return topics.filter { t in
            ([t.name.pl, t.name.en, t.name.de] + (t.aliases ?? [])).contains { Self.fold($0).contains(q) }
        }
    }

    static func fold(_ s: String) -> String {
        s.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
            .replacingOccurrences(of: "ł", with: "l")
            .trimmingCharacters(in: .whitespaces)
    }
}
