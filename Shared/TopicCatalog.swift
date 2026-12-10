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
    /// Kanały dedykowane: każdy ich wpis należy do tematu.
    var feeds: [String]? = nil
    /// Słowa kluczowe (reguły w `NewsEngine.pattern(for:)`), szukane w kanałach `keywordFeeds`.
    var keywords: [String]? = nil
    var keywordFeeds: [String]? = nil

    /// Wszystkie kanały, które trzeba pobrać dla tematu.
    var allFeeds: [String] { Array(Set((feeds ?? []) + (keywords?.isEmpty == false ? keywordFeeds ?? [] : []))).sorted() }

    var title: String { name.value(for: L10n.code) }
}

nonisolated struct TopicCategory: Codable, Hashable, Identifiable, Sendable {
    let id: String
    let name: LocalizedName

    var title: String { name.value(for: L10n.code) }
}

/// Katalog tematów i kanałów RSS. Generowany z `server/app/catalog.py`:
/// `python3 -m app.app_catalog SNAPSHOT.json ../Shared/Topics.json ../docs/catalog.json` (w `server/`).
/// Nowsza wersja z GitHub Pages (`docs/catalog.json`) jest pobierana raz na dobę i używana od następnego uruchomienia.
nonisolated struct TopicCatalog: Codable, Sendable {
    var version: Int? = nil
    let categories: [TopicCategory]
    var feeds: [String: String]? = nil
    /// Nazwy serwisów po nazwie hosta („tvn24.pl” → „TVN24”).
    var sources: [String: String]? = nil
    let topics: [Topic]

    private final class BundleToken {}

    static let remoteURL = URL(string: "https://highhopesgamer.github.io/codziennik/catalog.json")!
    static var cachedURL: URL { AppGroup.containerURL.appendingPathComponent("catalog.json") }
    static let checkedKey = "catalogCheckedAt"

    static let bundled: TopicCatalog = {
        guard let url = Bundle(for: BundleToken.self).url(forResource: "Topics", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let catalog = try? JSONDecoder().decode(TopicCatalog.self, from: data) else {
            return TopicCatalog(categories: [], topics: [])
        }
        return catalog
    }()

    /// Katalog z aplikacji albo nowszy, pobrany wcześniej z GitHub Pages.
    static let shared: TopicCatalog = {
        if let data = try? Data(contentsOf: cachedURL), let cached = decodeValid(data),
           (cached.version ?? 0) > (bundled.version ?? 0) {
            return cached
        }
        return bundled
    }()

    /// Katalog nadający się do użycia: z tematami i kanałami.
    static func decodeValid(_ data: Data) -> TopicCatalog? {
        guard let c = try? JSONDecoder().decode(TopicCatalog.self, from: data),
              !c.topics.isEmpty, !(c.feeds ?? [:]).isEmpty else { return nil }
        return c
    }

    /// Raz na dobę sprawdza nowszy katalog na GitHub Pages (bez danych użytkownika).
    static func checkForUpdate(now: Date = .now, session: URLSession = .shared) async {
        let last = AppGroup.defaults.double(forKey: checkedKey)
        guard now.timeIntervalSince1970 - last > 24 * 3600 else { return }
        AppGroup.defaults.set(now.timeIntervalSince1970, forKey: checkedKey)
        var request = URLRequest(url: remoteURL, timeoutInterval: 15)
        request.cachePolicy = .reloadIgnoringLocalCacheData
        guard let (data, response) = try? await session.data(for: request),
              (response as? HTTPURLResponse)?.statusCode == 200,
              let remote = decodeValid(data),
              (remote.version ?? 0) > (shared.version ?? 0) else { return }
        try? data.write(to: cachedURL, options: .atomic)
    }

    func feedURL(_ id: String) -> URL? { feeds?[id].flatMap(URL.init(string:)) }

    /// Czytelna nazwa serwisu dla adresu (jak `source_name` na serwerze).
    func sourceName(for urlString: String) -> String {
        guard var host = URL(string: urlString)?.host()?.lowercased() else { return "" }
        if host.hasPrefix("www.") { host.removeFirst(4) }
        let original = host
        while !host.isEmpty {
            if let name = sources?[host] { return name }
            guard let dot = host.firstIndex(of: ".") else { break }
            host = String(host[host.index(after: dot)...])
        }
        return original
    }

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
