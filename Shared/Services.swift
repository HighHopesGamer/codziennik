import Foundation

nonisolated enum ServiceError: Error {
    case badResponse(Int)
}

/// Klient API Codziennika.
nonisolated enum NewsClient {
    static func fetch(topics: [String], session: URLSession = .shared) async throws -> NewsResponse {
        var lastError: Error = ServiceError.badResponse(0)
        for base in [ServerConfig.baseURL, ServerConfig.lanURL].compactMap({ $0 }) {
            do {
                return try await fetch(topics: topics, base: base, session: session)
            } catch {
                lastError = error
            }
        }
        throw lastError
    }

    static func request(topics: [String], base: URL) -> URLRequest {
        var components = URLComponents(url: base.appendingPathComponent("news"), resolvingAgainstBaseURL: false)!
        components.queryItems = [URLQueryItem(name: "topics", value: topics.joined(separator: ",")),
                                 URLQueryItem(name: "limit", value: "8")]
        var request = URLRequest(url: components.url!, timeoutInterval: 12)
        request.setValue("Bearer \(ServerConfig.apiKey)", forHTTPHeaderField: "Authorization")
        request.cachePolicy = .reloadIgnoringLocalCacheData
        return request
    }

    private static func fetch(topics: [String], base: URL, session: URLSession) async throws -> NewsResponse {
        let (data, response) = try await session.data(for: request(topics: topics, base: base))
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard status == 200 else { throw ServiceError.badResponse(status) }
        return try JSONDecoder().decode(NewsResponse.self, from: data)
    }
}

/// Pogoda z Open-Meteo (bez klucza, dane CC BY 4.0). Wysyłamy tylko zaokrąglone współrzędne.
nonisolated enum WeatherClient {
    static func url(for place: WeatherPlace) -> URL {
        let p = place.rounded
        var c = URLComponents(string: "https://api.open-meteo.com/v1/forecast")!
        c.queryItems = [
            URLQueryItem(name: "latitude", value: String(format: "%.2f", p.latitude)),
            URLQueryItem(name: "longitude", value: String(format: "%.2f", p.longitude)),
            URLQueryItem(name: "current", value: "temperature_2m,apparent_temperature,weather_code,is_day,wind_speed_10m,relative_humidity_2m"),
            URLQueryItem(name: "daily", value: "temperature_2m_max,temperature_2m_min,precipitation_probability_max"),
            URLQueryItem(name: "timezone", value: "auto"),
            URLQueryItem(name: "forecast_days", value: "1"),
        ]
        return c.url!
    }

    private struct Response: Decodable {
        struct Current: Decodable {
            let temperature_2m: Double
            let apparent_temperature: Double
            let weather_code: Int
            let is_day: Int
            let wind_speed_10m: Double
            let relative_humidity_2m: Double
        }
        struct Daily: Decodable {
            let temperature_2m_max: [Double?]
            let temperature_2m_min: [Double?]
            let precipitation_probability_max: [Int?]
        }
        let current: Current
        let daily: Daily
    }

    static func fetch(place: WeatherPlace, session: URLSession = .shared) async throws -> WeatherSnapshot {
        let (data, response) = try await session.data(for: URLRequest(url: url(for: place), timeoutInterval: 12))
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard status == 200 else { throw ServiceError.badResponse(status) }
        return try parse(data, placeName: place.name)
    }

    static func parse(_ data: Data, placeName: String, now: Date = .now) throws -> WeatherSnapshot {
        let r = try JSONDecoder().decode(Response.self, from: data)
        return WeatherSnapshot(
            placeName: placeName,
            temperature: r.current.temperature_2m,
            apparentTemperature: r.current.apparent_temperature,
            code: r.current.weather_code,
            isDay: r.current.is_day == 1,
            windSpeed: r.current.wind_speed_10m,
            humidity: r.current.relative_humidity_2m,
            high: r.daily.temperature_2m_max.first.flatMap { $0 } ?? r.current.temperature_2m,
            low: r.daily.temperature_2m_min.first.flatMap { $0 } ?? r.current.temperature_2m,
            precipitationChance: r.daily.precipitation_probability_max.first.flatMap { $0 } ?? 0,
            fetchedAt: now)
    }

    struct GeoResult: Decodable, Hashable, Identifiable, Sendable {
        let id: Int
        let name: String
        let latitude: Double
        let longitude: Double
        let country: String?
        let admin1: String?

        var place: WeatherPlace { WeatherPlace(name: name, latitude: latitude, longitude: longitude) }
        var subtitle: String { [admin1, country].compactMap { $0 }.joined(separator: ", ") }
    }

    /// Wyszukiwanie miast (Open-Meteo Geocoding).
    static func searchCities(_ query: String, language: String, session: URLSession = .shared) async throws -> [GeoResult] {
        var c = URLComponents(string: "https://geocoding-api.open-meteo.com/v1/search")!
        c.queryItems = [URLQueryItem(name: "name", value: query), URLQueryItem(name: "count", value: "8"),
                        URLQueryItem(name: "language", value: language), URLQueryItem(name: "format", value: "json")]
        struct R: Decodable { let results: [GeoResult]? }
        let (data, _) = try await session.data(from: c.url!)
        return try JSONDecoder().decode(R.self, from: data).results ?? []
    }
}
