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

    @Test func normalizedFillsFiveSlots() {
        let result = BoardSettings.normalized(["kolarstwo"], count: BoardSettings.maxSlots)
        #expect(result.count == 5)
        #expect(result.first == "kolarstwo")
        #expect(Set(result).count == 5)
        #expect(BoardSettings.normalized([], count: 5) == BoardSettings.defaultTopics + BoardSettings.extraDefaultTopics)
    }

    @Test func layoutsShowThreeFourOrFiveTopics() {
        #expect(BoardLayout.clockWeather.newsCount == 3)
        #expect(BoardLayout.weather.newsCount == 4)
        #expect(BoardLayout.news.newsCount == 5)
        #expect(BoardLayout.clockWeather.showsClock && BoardLayout.clockWeather.showsWeather)
        #expect(!BoardLayout.weather.showsClock && BoardLayout.weather.showsWeather)
        #expect(!BoardLayout.news.showsClock && !BoardLayout.news.showsWeather)
        for layout in BoardLayout.allCases {
            let s = BoardView.shares(layout)
            #expect(abs(s.clock + s.weather + s.news - 1) < 0.001)
        }
    }

    @Test func layoutTitlesAreTranslated() {
        for layout in BoardLayout.allCases {
            for lang in ["pl", "en", "de"] {
                let t = L10n.tr("layout.\(layout.rawValue)", lang: lang)
                #expect(!t.isEmpty && !t.hasPrefix("layout."))
            }
        }
    }

    @Test func clockGetsAnEntryEveryFullMinute() {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Europe/Warsaw")!
        let now = cal.date(from: DateComponents(year: 2026, month: 12, day: 11, hour: 7, minute: 31, second: 20))!
        let dates = ClockSchedule.minuteDates(after: now, count: 180, calendar: cal)
        #expect(dates.count == 180)
        #expect(cal.component(.minute, from: dates[0]) == 32)
        #expect(cal.component(.second, from: dates[0]) == 0)
        #expect(zip(dates, dates.dropFirst()).allSatisfy { $1.timeIntervalSince($0) == 60 })
        #expect(dates.last!.timeIntervalSince(now) > 2.9 * 3600)
    }

    @Test func timelineStaysSmallEnoughForWidgetKit() {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Europe/Warsaw")!
        let now = cal.date(from: DateComponents(year: 2026, month: 12, day: 12, hour: 8, minute: 1, second: 5))!
        // 180 wpisów z pełną tablicą przekraczało limit archiwum (puste kreski w trybie bezbarwnym).
        let clock = ClockSchedule.entryDates(after: now, showsClock: true, calendar: cal)
        #expect(clock.count <= 60)
        // Zapas ponad odświeżanie danych, żeby zegar nie stanął.
        #expect(clock.last!.timeIntervalSince(now) > Double(ClockSchedule.clockRefreshMinutes + 10) * 60)

        // Układy bez zegara: co kwadrans, razem z pełną godziną (rotacja wiadomości).
        let noClock = ClockSchedule.entryDates(after: now, showsClock: false, calendar: cal)
        #expect(noClock.count == 12)
        #expect(noClock.allSatisfy { cal.component(.minute, from: $0) % 15 == 0 })
        #expect(noClock.contains { cal.component(.minute, from: $0) == 0 })
    }

    @Test func freshDataIsShownWithoutWaitingForNetwork() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        var snapshot = SampleBoard.snapshot
        let topics = Array(snapshot.news.keys)
        snapshot.newsFetchedAt = now.addingTimeInterval(-600)
        snapshot.weather?.fetchedAt = now.addingTimeInterval(-1200)
        #expect(SnapshotStore.age(of: snapshot, topics: topics, place: nil, now: now) == 1200)
        // Nowy temat, inne miasto albo brak danych: trzeba pobrać.
        #expect(SnapshotStore.age(of: snapshot, topics: topics + ["nowy"], place: nil, now: now) == nil)
        #expect(SnapshotStore.age(of: snapshot, topics: topics,
                                  place: WeatherPlace(name: "Inne", latitude: 0, longitude: 0), now: now) == nil)
        #expect(SnapshotStore.age(of: .empty, topics: [], place: nil, now: now) == nil)
        // Widget musi pobrać nowe dane przy najbliższym planowym odświeżeniu.
        #expect(SnapshotStore.widgetMaxAge < Double(ClockSchedule.clockRefreshMinutes) * 60)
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

@Suite("Linki")
struct NetworkingTests {
    @Test func deepLinkRoundTrip() throws {
        let item = NewsItem(title: "t", summary: "", source: "s", url: "https://www.rmf24.pl/a?b=1&c=ą", published: 0)
        let link = try #require(DeepLink.article(item))
        #expect(link.scheme == "codziennik")
        #expect(DeepLink.articleURL(from: link)?.absoluteString == URL(string: item.url)?.absoluteString)
    }

    @Test func weatherOpensAppleAppAndClockShowsHelp() {
        #expect(DeepLink.target(from: DeepLink.weather)?.scheme == "weather")
        #expect(DeepLink.target(from: DeepLink.clockHelp) == nil)
        for lang in ["pl", "en", "de"] {
            for key in ["widget.clockAction", "clock.help.title", "clock.help.message"] {
                #expect(L10n.tr(key, lang: lang) != key)
            }
        }
        #expect(DeepLink.target(from: URL(string: "codziennik://settings")!) == nil)
        #expect(DeepLink.target(from: URL(string: "other://clock")!) == nil)
        #expect(DeepLink.target(from: URL(string: "codziennik://article?u=https://a.pl/x")!)?.absoluteString == "https://a.pl/x")
    }

    @Test func deepLinkRejectsNonWebTargets() {
        #expect(DeepLink.articleURL(from: URL(string: "codziennik://article?u=javascript:alert(1)")!) == nil)
        #expect(DeepLink.articleURL(from: URL(string: "codziennik://article?u=file:///etc/passwd")!) == nil)
        #expect(DeepLink.articleURL(from: URL(string: "other://article?u=https://a.pl")!) == nil)
    }
}
