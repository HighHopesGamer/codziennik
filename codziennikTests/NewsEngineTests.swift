import Foundation
import Testing
@testable import codziennik

@Suite("Pobieranie RSS w aplikacji")
struct NewsEngineTests {
    let catalog = TopicCatalog.bundled

    @Test func catalogHasFeedsForEveryTopic() {
        #expect(catalog.topics.count >= 100)
        #expect((catalog.version ?? 0) > 0)
        for t in catalog.topics {
            #expect(!t.allFeeds.isEmpty, "\(t.id)")
            for f in t.allFeeds { #expect(catalog.feedURL(f)?.scheme == "https", "\(t.id) \(f)") }
        }
        // Telefon pobiera najwyżej kilkadziesiąt kanałów nawet dla trzech tematów ze słowami kluczowymi.
        #expect(catalog.topics.map(\.allFeeds.count).max()! <= 40)
    }

    @Test func sourceNames() {
        #expect(catalog.sourceName(for: "https://www.rmf24.pl/fakty/a") == "RMF24")
        #expect(catalog.sourceName(for: "https://sportowefakty.wp.pl/x") == "WP SportoweFakty")
        #expect(catalog.sourceName(for: "https://wiadomosci.wp.pl/x") == "WP")
        #expect(catalog.sourceName(for: "https://nieznany.example.org/x") == "nieznany.example.org")
    }

    @Test func keywordRules() throws {
        let prefix = try #require(NewsEngine.pattern(for: "Tatr"))
        #expect(prefix.matches("Wypadek w Tatrach"))
        #expect(!prefix.matches("Teatr Wielki"))
        let exact = try #require(NewsEngine.pattern(for: "=AI"))
        #expect(exact.matches("Nowy model AI od Google"))
        #expect(!exact.matches("Kaiak i ai"))
        let word = try #require(NewsEngine.pattern(for: "~kolej"))
        #expect(word.matches("Kolej podnosi ceny"))
        #expect(!word.matches("Kolejny rekord"))
        let phrase = try #require(NewsEngine.pattern(for: "turystyka górska"))
        #expect(phrase.matches("Turystyka  górska przyciąga"))
    }

    @Test func parsesRSSAndAtom() {
        let rss = """
        <?xml version="1.0" encoding="UTF-8"?><rss><channel><title>K</title>
        <item><title><![CDATA[Pierwszy &amp; tytuł]]></title><link>https://tvn24.pl/a</link>
        <pubDate>Wed, 09 Dec 2026 10:00:00 +0100</pubDate><description>&lt;p&gt;Opis zdarzenia, które było naprawdę bardzo długie i ciekawe.&lt;/p&gt;</description></item>
        </channel></rss>
        """
        let e = FeedParser.parse(Data(rss.utf8))
        #expect(e.count == 1)
        #expect(NewsText.cleanTitle(e.first?.title) == "Pierwszy & tytuł")
        #expect(e.first?.date == Date(timeIntervalSince1970: 1796806800))
        let atom = """
        <feed xmlns="http://www.w3.org/2005/Atom"><entry><title>Atom</title>
        <link rel="alternate" href="https://x.pl/b"/><updated>2026-12-09T09:00:00Z</updated>
        <summary>Krótko</summary></entry></feed>
        """
        let a = FeedParser.parse(Data(atom.utf8))
        #expect(a.first?.link == "https://x.pl/b")
        #expect(a.first?.date == Date(timeIntervalSince1970: 1796806800))
    }

    @Test func cleaningAndFirstSentence() {
        #expect(NewsText.clean("<p>Ala&nbsp;ma kota. Czytaj więcej</p>") == "Ala ma kota.")
        #expect(NewsText.cleanTitle("[WIDEO] Tytuł") == "Tytuł")
        let text = "Prezydent m.in. spotkał się dziś z premierem w Warszawie i rozmawiał. Drugie zdanie tutaj."
        #expect(NewsText.firstSentence(text) == "Prezydent m.in. spotkał się dziś z premierem w Warszawie i rozmawiał.")
        let long = String(repeating: "słowo ", count: 60)
        #expect(NewsText.firstSentence(long).count <= 170)
        #expect(NewsText.firstSentence(long).hasSuffix("…"))
        #expect(NewsText.isRedundant("Pierwszy tytuł!", title: "Pierwszy tytuł"))
        #expect(HTMLEntities.decode("&#8222;cytat&#x201D; &oacute;") == "„cytat” ó")
    }

    @Test func dealSummaryKeepsPrices() {
        let raw = "<strong>79,99zł - Allegro</strong> ✔️ Woda perfumowana ⭐️ Zapach na lato • 100 ml"
        #expect(NewsText.dealSummary(raw) == "79,99 zł · Allegro · Woda perfumowana, Zapach na lato, 100 ml")
        #expect(NewsText.bulletsToCommas("Temp. 5°C") == "Temp. 5°C")
    }

    @Test func selectionPrefersDedicatedFeedsAndLimitsSources() {
        let topic = Topic(id: "t", category: "c", name: LocalizedName(pl: "T", en: "T", de: "T"),
                          feeds: ["own"], keywords: ["Tatr"], keywordFeeds: ["general"])
        let now: TimeInterval = 1_800_000_000
        func e(_ title: String, feed: String, source: String, age: Double, summary: String = "") -> FeedEntry {
            FeedEntry(title: title, summary: summary, source: source, url: "https://x/\(title)",
                      published: now - age * 3600, feed: feed)
        }
        let pool = [
            e("Własny 1", feed: "own", source: "A", age: 1), e("Własny 2", feed: "own", source: "A", age: 2),
            e("Własny 3", feed: "own", source: "A", age: 3),
            e("Lawina w Tatrach", feed: "general", source: "B", age: 4),
            e("Inny temat", feed: "general", source: "B", age: 1),
            e("Tatry w opisie", feed: "other", source: "C", age: 1),  // kanał spoza tematu
            e("Własny 1!", feed: "own", source: "D", age: 5),        // duplikat tytułu
        ]
        let out = NewsEngine.select(topic: topic, pool: pool, now: now).map(\.title)
        // „Własny 3” wchodzi dopiero po limicie 2 na serwis; wynik jest posortowany od najnowszych.
        #expect(out == ["Własny 1", "Własny 2", "Własny 3", "Lawina w Tatrach"])
        let capped = NewsEngine.select(topic: topic, pool: pool, now: now)
        #expect(!capped.contains { $0.feed == "other" })
    }

    @Test func pageDescription() {
        let html = #"<head><meta property="og:description" content="Ratownicy TOPR prowadzili akcję przez całą noc w rejonie Giewontu. Więcej w tekście."></head>"#
        #expect(DescriptionStore.parseDescription(html) == "Ratownicy TOPR prowadzili akcję przez całą noc w rejonie Giewontu.")
    }
}
