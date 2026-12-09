import Foundation
import Testing
@testable import codziennik

@Suite("Katalog tematów")
struct TopicCatalogTests {
    let catalog = TopicCatalog.shared

    @Test func hasAtLeastHundredUniqueTopics() {
        #expect(catalog.topics.count >= 100)
        #expect(Set(catalog.topics.map(\.id)).count == catalog.topics.count)
    }

    @Test func everyTopicHasValidCategoryAndNames() {
        let categories = Set(catalog.categories.map(\.id))
        for topic in catalog.topics {
            #expect(categories.contains(topic.category), "\(topic.id)")
            #expect(!topic.name.pl.isEmpty && !topic.name.en.isEmpty && !topic.name.de.isEmpty, "\(topic.id)")
        }
    }

    @Test func specificTopicsRequestedByUserExist() {
        for id in ["polityka-polska", "polityka-swiatowa", "fotografia", "sport", "kolarstwo", "okazje"] {
            #expect(catalog.topic(id) != nil, "\(id)")
        }
    }

    @Test func searchIgnoresDiacriticsAndCase() {
        #expect(catalog.search("lodz").contains { $0.id == "lodz" })
        #expect(catalog.search("KOLARSTWO").contains { $0.id == "kolarstwo" })
        #expect(catalog.search("photography").contains { $0.id == "fotografia" })
        #expect(catalog.search("zzzz").isEmpty)
        #expect(catalog.search("  ").count == catalog.topics.count)
        #expect(catalog.search("promocje").contains { $0.id == "okazje" })
    }

    @Test func searchUsesAliases() {
        #expect(catalog.search("pepper").first?.id == "okazje")
        #expect(catalog.search("f1").contains { $0.id == "motorsport" })
        #expect(catalog.search("zus").contains { $0.id == "emerytury" })
        #expect(catalog.search("chatgpt").contains { $0.id == "sztuczna-inteligencja" })
        #expect(catalog.search("swiatek").contains { $0.id == "tenis" })
    }
}

@Suite("Ustawienia tablicy")
struct BoardSettingsTests {
    @Test func normalizedKeepsOrderAndRemovesDuplicatesAndUnknown() {
        #expect(BoardSettings.normalized(["kolarstwo", "kolarstwo", "nieznany", "fotografia", "sport"])
                == ["kolarstwo", "fotografia", "sport"])
    }

    @Test func normalizedFillsMissingSlotsWithDefaults() {
        let result = BoardSettings.normalized(["sport"])
        #expect(result.count == 3)
        #expect(result.first == "sport")
        #expect(Set(result).count == 3)
        #expect(BoardSettings.normalized([]) == BoardSettings.defaultTopics)
    }

    @Test func normalizedTrimsToThree() {
        #expect(BoardSettings.normalized(["usa", "azja", "tenis", "szachy"]) == ["usa", "azja", "tenis"])
    }

    @Test func placeIsRoundedToAboutOneKilometre() {
        let p = WeatherPlace(name: "X", latitude: 52.229676, longitude: 21.012229).rounded
        #expect(p.latitude == 52.23)
        #expect(p.longitude == 21.01)
    }
}

@Suite("Rotacja wiadomości co godzinę")
struct RotationTests {
    func items(_ n: Int, summaries: Bool = true) -> [NewsItem] {
        (0..<n).map { NewsItem(title: "T\($0)", summary: summaries ? "S\($0)" : "", source: "Src", url: "https://x/\($0)",
                               published: 1_000_000 - Double($0) * 60) }
    }

    func date(hour: Int) -> Date { Date(timeIntervalSince1970: Double(hour) * 3600 + 120) }

    @Test func emptyGivesNil() {
        #expect(BoardSnapshot.rotatedItem([], at: .now) == nil)
    }

    @Test func singleItemAlwaysShown() {
        let one = items(1)
        #expect(BoardSnapshot.rotatedItem(one, at: date(hour: 5))?.title == "T0")
        #expect(BoardSnapshot.rotatedItem(one, at: date(hour: 6))?.title == "T0")
    }

    @Test func changesEveryHourWithinWindowOfFour() {
        let list = items(6)
        let shown = (0..<8).map { BoardSnapshot.rotatedItem(list, at: date(hour: 1000 + $0))!.title }
        #expect(Set(shown) == ["T0", "T1", "T2", "T3"])
        for i in 1..<shown.count { #expect(shown[i] != shown[i - 1]) }
    }

    @Test func offsetShowsOtherStoryAndCyclesWholePool() {
        let list = items(8)
        let at = date(hour: 500)
        let base = BoardSnapshot.rotatedItem(list, at: at)!.title
        let shown = (0..<8).map { BoardSnapshot.rotatedItem(list, at: at, offset: $0)!.title }
        #expect(shown[0] == base)
        #expect(shown[1] != base)
        #expect(Set(shown).count == 8)  // ↻ przechodzi przez całą pulę, także poza okno 4
        #expect(BoardSnapshot.rotatedItem(list, at: at, offset: 8)!.title == base)
    }

    @Test func offsetWithSingleItemKeepsIt() {
        #expect(BoardSnapshot.rotatedItem(items(1), at: date(hour: 3), offset: 5)?.title == "T0")
    }

    @Test func sameHourGivesSameItem() {
        let list = items(5)
        let a = BoardSnapshot.rotatedItem(list, at: Date(timeIntervalSince1970: 3600 * 77 + 10))
        let b = BoardSnapshot.rotatedItem(list, at: Date(timeIntervalSince1970: 3600 * 77 + 3500))
        #expect(a == b)
    }
}

@Suite("Pogoda")
struct WeatherTests {
    @Test func wmoCodesMapToConditions() {
        #expect(WeatherCondition(code: 0) == .clear)
        #expect(WeatherCondition(code: 2) == .partlyCloudy)
        #expect(WeatherCondition(code: 45) == .fog)
        #expect(WeatherCondition(code: 63) == .rain)
        #expect(WeatherCondition(code: 75) == .snow)
        #expect(WeatherCondition(code: 95) == .thunderstorm)
        #expect(WeatherCondition(code: 1234) == .unknown)
    }

    @Test func nightUsesMoonSymbol() {
        #expect(WeatherCondition.clear.symbol(isDay: false) == "moon.stars")
        #expect(WeatherCondition.clear.symbol(isDay: true) == "sun.max")
    }

    @Test func parsesOpenMeteoResponse() throws {
        let json = """
        {"current":{"temperature_2m":-1.4,"apparent_temperature":-5.0,"weather_code":3,"is_day":0,
        "wind_speed_10m":8.2,"relative_humidity_2m":91},
        "daily":{"temperature_2m_max":[2.1],"temperature_2m_min":[-1.6],"precipitation_probability_max":[12]}}
        """
        let w = try WeatherClient.parse(Data(json.utf8), placeName: "Warszawa")
        #expect(w.temperature == -1.4)
        #expect(w.condition == .cloudy)
        #expect(w.isDay == false)
        #expect(w.high == 2.1 && w.low == -1.6)
        #expect(w.precipitationChance == 12)
        #expect(w.placeName == "Warszawa")
    }

    @Test func parsesMissingDailyValues() throws {
        let json = """
        {"current":{"temperature_2m":5,"apparent_temperature":3,"weather_code":0,"is_day":1,
        "wind_speed_10m":1,"relative_humidity_2m":50},
        "daily":{"temperature_2m_max":[null],"temperature_2m_min":[],"precipitation_probability_max":[null]}}
        """
        let w = try WeatherClient.parse(Data(json.utf8), placeName: "")
        #expect(w.high == 5 && w.low == 5 && w.precipitationChance == 0)
    }

    @Test func degreesNeverShowMinusZero() {
        #expect(BoardView.degrees(-0.3) == "0°")
        #expect(BoardView.degrees(-1.6) == "-2°")
        #expect(BoardView.degrees(21.5) == "22°")
    }

    @Test func requestSendsOnlyRoundedCoordinates() {
        let url = WeatherClient.url(for: WeatherPlace(name: "X", latitude: 50.061947, longitude: 19.936856)).absoluteString
        #expect(url.contains("latitude=50.06"))
        #expect(url.contains("longitude=19.94"))
        #expect(!url.contains("50.0619"))
    }
}

@Suite("Serwer i linki")
struct NetworkingTests {
    @Test func newsRequestHasAuthAndTopics() {
        let r = NewsClient.request(topics: ["a", "b", "c"], base: URL(string: "https://example.com/v1/")!)
        #expect(r.url?.absoluteString == "https://example.com/v1/news?topics=a,b,c&limit=8")
        #expect(r.value(forHTTPHeaderField: "Authorization")?.hasPrefix("Bearer ") == true)
    }

    @Test func decodesServerResponse() throws {
        let json = """
        {"updated_at":1796853082,"generated_at":1796853107,"topics":{"kolarstwo":[{"title":"Tytuł",
        "summary":"Zdanie.","source":"Naszosie.pl","url":"https://naszosie.pl/a","published":1796846764}]}}
        """
        let r = try JSONDecoder().decode(NewsResponse.self, from: Data(json.utf8))
        #expect(r.topics["kolarstwo"]?.first?.source == "Naszosie.pl")
    }

    @Test func deepLinkRoundTrip() throws {
        let item = NewsItem(title: "t", summary: "", source: "s", url: "https://www.rmf24.pl/a?b=1&c=ą", published: 0)
        let link = try #require(DeepLink.article(item))
        #expect(link.scheme == "codziennik")
        #expect(DeepLink.articleURL(from: link)?.absoluteString == URL(string: item.url)?.absoluteString)
    }

    @Test func deepLinkRejectsNonWebTargets() {
        #expect(DeepLink.articleURL(from: URL(string: "codziennik://article?u=javascript:alert(1)")!) == nil)
        #expect(DeepLink.articleURL(from: URL(string: "codziennik://article?u=file:///etc/passwd")!) == nil)
        #expect(DeepLink.articleURL(from: URL(string: "other://article?u=https://a.pl")!) == nil)
    }
}
