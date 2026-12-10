import Foundation

/// Wpis z kanału po oczyszczeniu, przed przypisaniem do tematu.
nonisolated struct FeedEntry: Sendable, Equatable {
    let title: String
    var summary: String
    let source: String
    let url: String
    let published: TimeInterval
    let feed: String
}

/// Pobieranie RSS prosto z serwisów i dobór wiadomości do tematów (port `server/app/news.py`).
/// Pobieramy tylko kanały trzech wybranych tematów; żadne dane użytkownika nie są nigdzie wysyłane.
nonisolated enum NewsEngine {
    static let freshAge: TimeInterval = 72 * 3600      // preferowany wiek wpisów
    static let maxAge: TimeInterval = 7 * 24 * 3600    // starsze wpisy pomijamy
    static let maxPerSource = 2                        // różnorodność: najwyżej tyle wpisów z jednego serwisu
    static let itemsPerTopic = 8
    #if WIDGET_EXTENSION
    static let parallelFeeds = 3
    static let fetchPageDescriptions = false
    #else
    static let parallelFeeds = 6
    static let fetchPageDescriptions = true
    #endif
    static let enrichPerTopic = 4                      // ilu pierwszym wpisom bez opisu szukamy opisu na stronie
    static let userAgent = "Mozilla/5.0 (iPhone; CPU iPhone OS like Mac OS X) codziennik/1.0 (czytnik RSS)"

    // MARK: Dopasowanie do tematu

    /// Słowo kluczowe to początek wyrazu bez rozróżniania wielkości liter; „=X” – dokładne słowo
    /// z rozróżnianiem wielkości liter; „~x” – dokładne słowo bez rozróżniania.
    static func pattern(for keyword: String) -> NSRegularExpression? {
        let escape = NSRegularExpression.escapedPattern(for:)
        if keyword.hasPrefix("=") {
            return try? NSRegularExpression(pattern: "(?<!\\w)" + escape(String(keyword.dropFirst())) + "(?!\\w)")
        }
        if keyword.hasPrefix("~") {
            return try? NSRegularExpression(pattern: "(?<!\\w)" + escape(String(keyword.dropFirst())) + "(?!\\w)",
                                            options: .caseInsensitive)
        }
        let body = keyword.split(separator: " ").map { escape(String($0)) + "\\w*" }.joined(separator: "\\s+")
        return try? NSRegularExpression(pattern: "(?<!\\w)" + body, options: .caseInsensitive)
    }

    struct Matcher {
        let feeds: Set<String>
        let patterns: [NSRegularExpression]

        init(topic: Topic) {
            feeds = Set(topic.feeds ?? [])
            patterns = (topic.keywords ?? []).compactMap(NewsEngine.pattern(for:))
        }

        /// 2 = kanał dedykowany lub słowo w tytule, 1 = słowo tylko w opisie, 0 = brak.
        func score(_ e: FeedEntry) -> Int {
            if feeds.contains(e.feed) { return 2 }
            if patterns.contains(where: { $0.matches(e.title) }) { return 2 }
            if patterns.contains(where: { $0.matches(e.summary) }) { return 1 }
            return 0
        }
    }

    /// Najlepsze wpisy dla tematu: świeże i trafne, najwyżej 2 z jednego serwisu, bez powtórzeń.
    static func select(topic: Topic, pool: [FeedEntry], now: TimeInterval) -> [FeedEntry] {
        let matcher = Matcher(topic: topic)
        let allowed = Set(topic.allFeeds)
        let scored = pool.filter { allowed.contains($0.feed) }.map { (matcher.score($0), $0) }
        let fresh = scored.filter { $0.0 > 0 && now - $0.1.published <= freshAge }
        let strong = fresh.filter { $0.0 == 2 }.map(\.1)
        var chosen = strong
        if strong.count < 3 {
            chosen += fresh.filter { $0.0 == 1 }.map(\.1)
            if chosen.count < 3 {  // spokojny temat: sięgamy do starszych wpisów
                chosen += scored.filter { $0.0 == 2 && now - $0.1.published > freshAge }.map(\.1)
            }
        }
        var seen = Set<String>(), perSource: [String: Int] = [:], out: [FeedEntry] = []
        outer: for capped in [true, false] {
            for e in chosen {
                let key = String(NewsText.normalizeTitle(e.title).prefix(70))
                if seen.contains(key) || (capped && perSource[e.source, default: 0] >= maxPerSource) { continue }
                seen.insert(key)
                perSource[e.source, default: 0] += 1
                out.append(e)
                if out.count >= itemsPerTopic { break outer }
            }
        }
        return out.sorted { $0.published > $1.published }
    }

    // MARK: Kanały

    static func entries(feedID: String, data: Data, catalog: TopicCatalog, now: TimeInterval) -> [FeedEntry] {
        let isDeals = feedID.hasPrefix("pepper")
        let feedSource = catalog.sourceName(for: catalog.feeds?[feedID] ?? "")
        return FeedParser.parse(data).compactMap { raw in
            var title = NewsText.cleanTitle(raw.title)
            if isDeals { title = NewsText.cleanTitle(NewsText.replace(NewsText.dealHeat, in: title, with: "")) }
            let url = raw.link.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !title.isEmpty, !url.isEmpty else { return nil }
            var published = raw.date?.timeIntervalSince1970 ?? now
            if published > now + 3600 { published = now }
            guard now - published <= maxAge else { return nil }
            let html = raw.summary.isEmpty ? raw.content : raw.summary
            var summary = isDeals ? NewsText.dealSummary(html) : NewsText.firstSentence(NewsText.clean(html))
            if NewsText.isRedundant(summary, title: title) { summary = "" }
            let source = catalog.sourceName(for: url)
            return FeedEntry(title: title, summary: summary, source: source.contains(".") || source.isEmpty ? feedSource : source,
                             url: url, published: published, feed: feedID)
        }
    }

    static func request(_ url: URL, timeout: TimeInterval = 15) -> URLRequest {
        var r = URLRequest(url: url, timeoutInterval: timeout)
        r.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        return r
    }

    /// Pobiera kanały tematów i dobiera wiadomości. `nil`, gdy nie udało się pobrać żadnego kanału (brak sieci).
    static func fetch(topics ids: [String], catalog: TopicCatalog = .shared, session: URLSession = .shared,
                      now: Date = .now) async -> [String: [NewsItem]]? {
        let topics = ids.compactMap(catalog.topic)
        let feedIDs = Array(Set(topics.flatMap(\.allFeeds))).sorted()
        guard !feedIDs.isEmpty else { return [:] }
        let t = now.timeIntervalSince1970

        var pool: [FeedEntry] = []
        var succeeded = 0
        await withTaskGroup(of: [FeedEntry]?.self) { group in
            var pending = feedIDs[...]
            func addNext() {
                guard let id = pending.popFirst(), let url = catalog.feedURL(id) else { return }
                group.addTask {
                    guard let (data, response) = try? await session.data(for: request(url)),
                          (response as? HTTPURLResponse)?.statusCode == 200 else { return nil }
                    return entries(feedID: id, data: data, catalog: catalog, now: t)
                }
            }
            for _ in 0..<parallelFeeds { addNext() }
            for await result in group {
                if let result { pool += result; succeeded += 1 }
                addNext()
            }
        }
        guard succeeded > 0 else { return nil }
        pool.sort { $0.published > $1.published }

        var selected: [String: [FeedEntry]] = [:]
        for topic in topics { selected[topic.id] = select(topic: topic, pool: pool, now: t) }
        // Widget ma mało pamięci i czasu: opisy ze stron doczytuje tylko aplikacja (widget korzysta z jej pamięci podręcznej).
        await DescriptionStore.fill(&selected, perTopic: fetchPageDescriptions ? enrichPerTopic : 0, session: session, now: t)
        return selected.mapValues { $0.map {
            NewsItem(title: $0.title, summary: $0.summary, source: $0.source, url: $0.url, published: $0.published)
        } }
    }
}

/// Opisy pobrane ze stron artykułów, gdy RSS ich nie ma (np. RMF24). Pamięć podręczna w App Group.
nonisolated enum DescriptionStore {
    static var fileURL: URL { AppGroup.containerURL.appendingPathComponent("descriptions.json") }
    private static let metaDescription = try! NSRegularExpression(
        pattern: "<meta\\s+[^>]*(?:property|name)=[\"'](?:og:description|description|twitter:description)[\"'][^>]*>",
        options: .caseInsensitive)
    private static let content = try! NSRegularExpression(pattern: "content=[\"']([^\"']*)[\"']", options: .caseInsensitive)

    struct Entry: Codable { var text: String; var fetched: TimeInterval }

    static func fill(_ selected: inout [String: [FeedEntry]], perTopic: Int, session: URLSession, now: TimeInterval) async {
        var cache = (try? JSONDecoder().decode([String: Entry].self, from: Data(contentsOf: fileURL))) ?? [:]
        cache = cache.filter { now - $0.value.fetched < NewsEngine.maxAge }
        var missing: [String] = []
        for items in selected.values {
            for e in items.prefix(perTopic) where e.summary.isEmpty && cache[e.url] == nil && !missing.contains(e.url) {
                missing.append(e.url)
            }
        }
        if !missing.isEmpty {
            let found = await withTaskGroup(of: (String, String).self) { group in
                for url in missing {
                    group.addTask { (url, await description(of: url, session: session) ?? "") }
                }
                var out: [(String, String)] = []
                for await r in group { out.append(r) }
                return out
            }
            for (url, text) in found { cache[url] = Entry(text: text, fetched: now) }
            if let data = try? JSONEncoder().encode(cache) { try? data.write(to: fileURL, options: .atomic) }
        }
        for (topic, items) in selected {
            selected[topic] = items.map { e in
                var e = e
                if e.summary.isEmpty, let text = cache[e.url]?.text, !text.isEmpty,
                   !NewsText.isRedundant(text, title: e.title) {
                    e.summary = text
                }
                return e
            }
        }
    }

    /// Opis z nagłówka strony (og:description / description); czytamy najwyżej 300 kB, do `</head>`.
    static func description(of urlString: String, session: URLSession) async -> String? {
        guard let url = URL(string: urlString), url.scheme == "https" || url.scheme == "http" else { return nil }
        guard let (bytes, _) = try? await session.bytes(for: NewsEngine.request(url, timeout: 10)) else { return nil }
        var head = Data()
        do {
            for try await byte in bytes {
                head.append(byte)
                if head.count >= 300_000 { break }
                if byte == UInt8(ascii: ">"), head.count > 7,
                   head.suffix(7) == Data("</head>".utf8) { break }
            }
        } catch {}
        let html = String(decoding: head, as: UTF8.self)
        return parseDescription(html)
    }

    static func parseDescription(_ html: String) -> String? {
        for m in metaDescription.matches(in: html, range: NSRange(html.startIndex..., in: html)) {
            guard let tagRange = Range(m.range, in: html) else { continue }
            let tag = String(html[tagRange])
            if let c = content.firstMatch(in: tag, range: NSRange(tag.startIndex..., in: tag)),
               let r = Range(c.range(at: 1), in: tag) {
                let text = NewsText.clean(String(tag[r]))
                if text.count > 30 { return NewsText.firstSentence(text) }
            }
        }
        return nil
    }
}

nonisolated extension NSRegularExpression {
    func matches(_ text: String) -> Bool {
        firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) != nil
    }
}
