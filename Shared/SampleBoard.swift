import Foundation

/// Przykładowe dane do podglądu (galeria widgetów, pierwsze uruchomienie bez sieci).
nonisolated enum SampleBoard {
    static let topics = ["najwazniejsze", "kolarstwo", "fotografia"]

    static var snapshot: BoardSnapshot {
        let now = Date.now.timeIntervalSince1970
        func item(_ key: String, _ source: String, ago: Double) -> NewsItem {
            NewsItem(title: L10n.tr("sample.\(key).title"), summary: L10n.tr("sample.\(key).summary"),
                     source: source, url: "https://example.com", published: now - ago)
        }
        return BoardSnapshot(
            weather: WeatherSnapshot(placeName: L10n.tr("sample.place"), temperature: 4, apparentTemperature: 1, code: 2,
                                     isDay: true, windSpeed: 14, humidity: 80, high: 6, low: -1,
                                     precipitationChance: 20, fetchedAt: .now),
            news: [
                "najwazniejsze": [item("news", "Codziennik", ago: 1800)],
                "kolarstwo": [item("cycling", "Codziennik", ago: 5400)],
                "fotografia": [item("photo", "Codziennik", ago: 9000)],
            ],
            newsFetchedAt: .now)
    }
}
