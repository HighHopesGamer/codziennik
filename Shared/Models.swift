import Foundation

nonisolated struct NewsItem: Codable, Hashable, Sendable {
    let title: String
    let summary: String
    let source: String
    let url: String
    let published: TimeInterval

    var publishedDate: Date { Date(timeIntervalSince1970: published) }
}

nonisolated struct NewsResponse: Codable, Sendable {
    let updatedAt: TimeInterval
    let topics: [String: [NewsItem]]

    enum CodingKeys: String, CodingKey {
        case updatedAt = "updated_at"
        case topics
    }
}

nonisolated struct WeatherSnapshot: Codable, Hashable, Sendable {
    var placeName: String
    var temperature: Double
    var apparentTemperature: Double
    var code: Int
    var isDay: Bool
    var windSpeed: Double
    var humidity: Double
    var high: Double
    var low: Double
    var precipitationChance: Int
    var fetchedAt: Date

    var condition: WeatherCondition { WeatherCondition(code: code) }
}

/// Wszystko, czego potrzebuje tablica: pogoda + wiadomości dla tematów. Zapisywane w App Group.
nonisolated struct BoardSnapshot: Codable, Sendable {
    var weather: WeatherSnapshot?
    var news: [String: [NewsItem]]
    var newsFetchedAt: Date?

    static let empty = BoardSnapshot(weather: nil, news: [:], newsFetchedAt: nil)

    /// Wiadomość pokazywana dla tematu w danej godzinie: co godzinę kolejna z najświeższych (okno `window`).
    /// `offset` (przycisk ↻) przesuwa wybór dalej – po całej puli, także poza okno godzinowe.
    static func rotatedItem(_ items: [NewsItem], at date: Date, offset: Int = 0, window: Int = 4) -> NewsItem? {
        guard !items.isEmpty else { return nil }
        let n = min(items.count, max(window, 1))
        let hour = Int(floor(date.timeIntervalSince1970 / 3600))
        let base = ((hour % n) + n) % n
        let count = items.count
        return items[(((base + offset) % count) + count) % count]
    }

    func item(for topic: String, at date: Date, offset: Int = 0) -> NewsItem? {
        Self.rotatedItem(news[topic] ?? [], at: date, offset: offset)
    }
}

/// Kody pogody WMO używane przez Open-Meteo.
nonisolated enum WeatherCondition: Sendable, Equatable {
    case clear, partlyCloudy, cloudy, fog, drizzle, rain, freezingRain, snow, showers, snowShowers, thunderstorm, unknown

    init(code: Int) {
        switch code {
        case 0: self = .clear
        case 1, 2: self = .partlyCloudy
        case 3: self = .cloudy
        case 45, 48: self = .fog
        case 51, 53, 55: self = .drizzle
        case 56, 57, 66, 67: self = .freezingRain
        case 61, 63, 65: self = .rain
        case 71, 73, 75, 77: self = .snow
        case 80, 81, 82: self = .showers
        case 85, 86: self = .snowShowers
        case 95, 96, 99: self = .thunderstorm
        default: self = .unknown
        }
    }

    var key: String {
        switch self {
        case .clear: return "clear"
        case .partlyCloudy: return "partlyCloudy"
        case .cloudy: return "cloudy"
        case .fog: return "fog"
        case .drizzle: return "drizzle"
        case .rain: return "rain"
        case .freezingRain: return "freezingRain"
        case .snow: return "snow"
        case .showers: return "showers"
        case .snowShowers: return "snowShowers"
        case .thunderstorm: return "thunderstorm"
        case .unknown: return "unknown"
        }
    }

    var title: String { L10n.tr("weather.\(key)") }

    func symbol(isDay: Bool) -> String {
        switch self {
        case .clear: return isDay ? "sun.max" : "moon.stars"
        case .partlyCloudy: return isDay ? "cloud.sun" : "cloud.moon"
        case .cloudy: return "cloud"
        case .fog: return "cloud.fog"
        case .drizzle: return "cloud.drizzle"
        case .rain: return "cloud.rain"
        case .freezingRain: return "cloud.sleet"
        case .snow: return "cloud.snow"
        case .showers: return "cloud.heavyrain"
        case .snowShowers: return "cloud.snow"
        case .thunderstorm: return "cloud.bolt.rain"
        case .unknown: return "thermometer.medium"
        }
    }
}
