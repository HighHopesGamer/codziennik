import Foundation

/// Lokalizacja pogody: bieżąca (GPS) albo wybrane miasto.
nonisolated struct WeatherPlace: Codable, Hashable, Sendable {
    var name: String
    var latitude: Double
    var longitude: Double

    /// Zaokrąglenie do ok. 1 km – do serwisu pogodowego nie wysyłamy dokładnej pozycji.
    var rounded: WeatherPlace {
        WeatherPlace(name: name, latitude: (latitude * 100).rounded() / 100, longitude: (longitude * 100).rounded() / 100)
    }

    static let warsaw = WeatherPlace(name: "Warszawa", latitude: 52.23, longitude: 21.01)
}

/// Układ dużego widgetu i tablicy w aplikacji.
nonisolated enum BoardLayout: String, CaseIterable, Identifiable, Sendable {
    /// Zegar + pogoda + 3 wiadomości.
    case clockWeather
    /// Pogoda + 4 wiadomości.
    case weather
    /// 5 wiadomości.
    case news

    var id: String { rawValue }
    static let storageKey = "boardLayout"

    var newsCount: Int {
        switch self {
        case .clockWeather: 3
        case .weather: 4
        case .news: 5
        }
    }
    var showsClock: Bool { self == .clockWeather }
    var showsWeather: Bool { self != .news }

    var title: String { L10n.tr("layout.\(rawValue)") }

    static var current: BoardLayout {
        get { AppGroup.defaults.string(forKey: storageKey).flatMap(BoardLayout.init(rawValue:)) ?? .clockWeather }
        set { AppGroup.defaults.set(newValue.rawValue, forKey: storageKey) }
    }
}

/// Ustawienia treści tablicy (tematy, pogoda) zapisane w App Group – wspólne dla aplikacji i widgetu.
nonisolated enum BoardSettings {
    static let topicsKey = "topics"
    static let useCurrentLocationKey = "useCurrentLocation"
    static let manualPlaceKey = "manualPlace"
    static let lastLocationKey = "lastLocation"

    /// Domyślna liczba tematów (układ z zegarem) i maksymalna (układ „5 wiadomości”).
    static let slotCount = 3
    static let maxSlots = 5
    static let storyOffsetKey = "storyOffset"
    static let onboardedKey = "onboarded"

    /// Przesunięcie rotacji wiadomości (przycisk ↻ „Pokaż inne wiadomości”).
    static var storyOffset: Int {
        get { AppGroup.defaults.integer(forKey: storyOffsetKey) }
        set { AppGroup.defaults.set(newValue, forKey: storyOffsetKey) }
    }

    /// Czy użytkownik wybrał już tematy przy pierwszym uruchomieniu.
    static var onboarded: Bool {
        get { AppGroup.defaults.bool(forKey: onboardedKey) }
        set { AppGroup.defaults.set(newValue, forKey: onboardedKey) }
    }
    static let defaultTopics = ["najwazniejsze", "technologie", "sport"]
    /// Uzupełnienie do pięciu tematów, gdy użytkownik wybierze układ z większą liczbą wiadomości.
    static let extraDefaultTopics = ["polityka-swiatowa", "gospodarka"]

    /// Wszystkie zapamiętane tematy (zawsze dokładnie 5). Układ pokazuje pierwsze `newsCount`,
    /// więc po powrocie do układu z mniejszą liczbą wiadomości wybór się nie gubi.
    static var allTopics: [String] {
        get { normalized(AppGroup.defaults.stringArray(forKey: topicsKey) ?? defaultTopics, count: maxSlots) }
        set { AppGroup.defaults.set(normalized(newValue, count: maxSlots), forKey: topicsKey) }
    }

    /// Tematy widoczne w bieżącym układzie.
    static var topics: [String] { Array(allTopics.prefix(BoardLayout.current.newsCount)) }

    static func normalized(_ ids: [String], count: Int = slotCount, catalog: TopicCatalog = .shared) -> [String] {
        var result: [String] = []
        for id in ids where catalog.topic(id) != nil && !result.contains(id) {
            result.append(id)
            if result.count == count { break }
        }
        let fill = defaultTopics + extraDefaultTopics + catalog.topics.map(\.id)
        for id in fill where result.count < count && !result.contains(id) {
            result.append(id)
        }
        return result
    }

    static var useCurrentLocation: Bool {
        get { AppGroup.defaults.object(forKey: useCurrentLocationKey) as? Bool ?? true }
        set { AppGroup.defaults.set(newValue, forKey: useCurrentLocationKey) }
    }

    static var manualPlace: WeatherPlace? {
        get { decode(manualPlaceKey) }
        set { encode(newValue, manualPlaceKey) }
    }

    /// Ostatnia znana bieżąca lokalizacja (zaokrąglona), zapisana przez aplikację lub widget.
    static var lastLocation: WeatherPlace? {
        get { decode(lastLocationKey) }
        set { encode(newValue?.rounded, lastLocationKey) }
    }

    private static func decode<T: Decodable>(_ key: String) -> T? {
        guard let data = AppGroup.defaults.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(T.self, from: data)
    }

    private static func encode<T: Encodable>(_ value: T?, _ key: String) {
        if let value, let data = try? JSONEncoder().encode(value) {
            AppGroup.defaults.set(data, forKey: key)
        } else {
            AppGroup.defaults.removeObject(forKey: key)
        }
    }
}

/// Pełne minuty po `date` – wpisy osi czasu widgetu, żeby zegar zmieniał się co minutę.
nonisolated enum ClockSchedule {
    /// Ile minut naprzód przygotowujemy wpisy z zegarem. Odświeżamy co `clockRefreshMinutes`, reszta to zapas.
    /// Nie zwiększać bez pomiaru: system odrzuca za duże archiwum osi czasu („too large timeline archive”)
    /// i zamiast treści zostają szare kreski. Tak było przy 180 wpisach w trybie bezbarwnym (12 MB).
    /// Archiwum trzyma każdy użyty styl ekranu osobno, a przycisk systemowy na zegarze dokłada ok. 30%.
    static let clockMinutes = 60
    static let clockRefreshMinutes = 45
    /// Bez zegara wystarczy wpis co kwadrans (wiek wiadomości, rotacja o pełnej godzinie).
    static let quarterHours = 12

    static func entryDates(after date: Date, showsClock: Bool, calendar: Calendar = .current) -> [Date] {
        if showsClock { return minuteDates(after: date, count: clockMinutes, calendar: calendar) }
        return minuteDates(after: date, count: quarterHours * 15, calendar: calendar)
            .filter { calendar.component(.minute, from: $0) % 15 == 0 }
    }

    static func minuteDates(after date: Date, count: Int, calendar: Calendar = .current) -> [Date] {
        guard count > 0 else { return [] }
        let first = calendar.nextDate(after: date, matching: DateComponents(second: 0),
                                      matchingPolicy: .nextTime) ?? date.addingTimeInterval(60)
        return (0..<count).map { first.addingTimeInterval(Double($0) * 60) }
    }
}
