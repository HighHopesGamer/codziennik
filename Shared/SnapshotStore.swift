import CoreLocation
import Foundation
#if canImport(WidgetKit)
import WidgetKit
#endif

/// Pobiera i zapamiętuje dane tablicy (pogoda + wiadomości) we wspólnym katalogu App Group.
/// Przy braku sieci zostają ostatnie poprawne dane.
nonisolated enum SnapshotStore {
    static var fileURL: URL { AppGroup.containerURL.appendingPathComponent("board-snapshot.json") }

    static let newsMaxAge: TimeInterval = 10 * 60
    static let weatherMaxAge: TimeInterval = 20 * 60

    /// Tak świeże dane widget pokazuje od razu, bez czekania na lokalizację i sieć. Po zmianie stylu ekranu
    /// system rysuje widget od nowa i do tego czasu widać same kreski.
    static let widgetMaxAge: TimeInterval = 40 * 60

    /// Wiek najstarszej części danych albo `nil`, gdy czegoś brakuje (np. nowo wybranego tematu).
    static func age(of snapshot: BoardSnapshot, topics: [String], place: WeatherPlace?, now: Date) -> TimeInterval? {
        guard let news = snapshot.newsFetchedAt, let weather = snapshot.weather,
              topics.allSatisfy({ snapshot.news[$0] != nil }),
              place == nil || place?.name == weather.placeName else { return nil }
        return max(0, now.timeIntervalSince(min(news, weather.fetchedAt)))
    }

    static func load() -> BoardSnapshot {
        guard let data = try? Data(contentsOf: fileURL),
              let snapshot = try? decoder.decode(BoardSnapshot.self, from: data) else { return .empty }
        return snapshot
    }

    static func save(_ snapshot: BoardSnapshot) {
        guard let data = try? encoder.encode(snapshot) else { return }
        try? data.write(to: fileURL, options: .atomic)
    }

    /// Miejsce pogody wg ustawień: bieżąca lokalizacja (świeża lub ostatnia znana) albo wybrane miasto.
    static func resolvePlace(location: LocationProvider?) async -> WeatherPlace {
        if !BoardSettings.useCurrentLocation, let manual = BoardSettings.manualPlace {
            return manual
        }
        if let location, let current = await location.currentLocation() {
            let previous = BoardSettings.lastLocation
            var name = previous?.name ?? ""
            let moved = previous.map { abs($0.latitude - current.coordinate.latitude) > 0.02
                || abs($0.longitude - current.coordinate.longitude) > 0.02 } ?? true
            if moved || name.isEmpty {
                name = await LocationProvider.placeName(for: current) ?? name
            }
            let place = WeatherPlace(name: name, latitude: current.coordinate.latitude, longitude: current.coordinate.longitude)
            BoardSettings.lastLocation = place
            return place.rounded
        }
        return BoardSettings.lastLocation ?? BoardSettings.manualPlace ?? .warsaw
    }

    /// Odświeża to, co jest nieaktualne (albo wszystko przy `force`), zapisuje i zwraca wynik.
    @discardableResult
    static func refresh(force: Bool = false, location: LocationProvider? = nil, now: Date = .now) async -> BoardSnapshot {
        var snapshot = load()
        let topics = BoardSettings.topics
        let place = await resolvePlace(location: location)

        let needsNews = force || snapshot.newsFetchedAt.map { now.timeIntervalSince($0) > newsMaxAge } ?? true
            || topics.contains { snapshot.news[$0] == nil }
        let needsWeather = force || snapshot.weather.map {
            now.timeIntervalSince($0.fetchedAt) > weatherMaxAge || $0.placeName != place.name
        } ?? true

        async let newsTask: [String: [NewsItem]]? = needsNews ? NewsEngine.fetch(topics: topics, now: now) : nil
        async let weatherTask: WeatherSnapshot? = needsWeather ? try? WeatherClient.fetch(place: place) : nil
        let (news, weather) = await (newsTask, weatherTask)

        if let news {
            // Temat bez wyników (np. chwilowo niedostępny kanał) zachowuje poprzednie wiadomości.
            for (topic, items) in news where !items.isEmpty || snapshot.news[topic] == nil {
                snapshot.news[topic] = items
            }
            // Nie trzymamy w pamięci tematów, których już nie wybrano.
            snapshot.news = snapshot.news.filter { topics.contains($0.key) }
            snapshot.newsFetchedAt = now
        }
        if let weather { snapshot.weather = weather }
        save(snapshot)
        return snapshot
    }

    /// Po zmianie ustawień: odświeżenie widgetów.
    static func reloadWidgets() {
        #if canImport(WidgetKit)
        WidgetCenter.shared.reloadAllTimelines()
        #endif
    }

    private static let encoder: JSONEncoder = {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .secondsSince1970
        return e
    }()

    private static let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .secondsSince1970
        return d
    }()
}
