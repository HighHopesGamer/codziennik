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

/// Ustawienia treści tablicy (tematy, pogoda) zapisane w App Group – wspólne dla aplikacji i widgetu.
nonisolated enum BoardSettings {
    static let topicsKey = "topics"
    static let useCurrentLocationKey = "useCurrentLocation"
    static let manualPlaceKey = "manualPlace"
    static let lastLocationKey = "lastLocation"

    static let slotCount = 3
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

    /// Trzy wybrane tematy (zawsze dokładnie 3, poprawne identyfikatory, bez powtórzeń).
    static var topics: [String] {
        get { normalized(AppGroup.defaults.stringArray(forKey: topicsKey) ?? defaultTopics) }
        set { AppGroup.defaults.set(normalized(newValue), forKey: topicsKey) }
    }

    static func normalized(_ ids: [String], catalog: TopicCatalog = .shared) -> [String] {
        var result: [String] = []
        for id in ids where catalog.topic(id) != nil && !result.contains(id) {
            result.append(id)
            if result.count == slotCount { break }
        }
        for id in defaultTopics + catalog.topics.map(\.id) where result.count < slotCount && !result.contains(id) {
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
