import Foundation

/// Linki z widgetu do aplikacji: `codziennik://article?u=<adres artykułu>`, `codziennik://clock`, `codziennik://weather`.
/// Widget może otworzyć tylko własną aplikację, więc to ona przekazuje stuknięcie dalej.
nonisolated enum DeepLink {
    static let scheme = "codziennik"

    /// Systemowe aplikacje otwierane stuknięciem w zegar i pogodę.
    enum SystemApp: String, CaseIterable, Sendable {
        case clock, weather

        /// Link w widgecie.
        var link: URL { URL(string: "\(DeepLink.scheme)://\(rawValue)")! }

        /// Adres aplikacji Apple: Zegar (Alarmy – tego samego adresu używa ekran blokady) albo Pogoda.
        var target: URL {
            switch self {
            case .clock: URL(string: "clock-alarm:default")!
            case .weather: URL(string: "weather://")!
            }
        }
    }

    /// Dokąd prowadzi link z widgetu: artykuł, Zegar albo Pogoda. Nieznane linki dają `nil`.
    static func target(from url: URL) -> URL? {
        if url.scheme == scheme, let app = url.host.flatMap(SystemApp.init(rawValue:)) { return app.target }
        return articleURL(from: url)
    }

    static func article(_ item: NewsItem) -> URL? {
        var c = URLComponents()
        c.scheme = scheme
        c.host = "article"
        c.queryItems = [URLQueryItem(name: "u", value: item.url)]
        return c.url
    }

    /// Adres artykułu z deep linku (tylko http/https).
    static func articleURL(from url: URL) -> URL? {
        guard url.scheme == scheme, url.host == "article",
              let value = URLComponents(url: url, resolvingAgainstBaseURL: false)?
                .queryItems?.first(where: { $0.name == "u" })?.value,
              let target = URL(string: value),
              let s = target.scheme?.lowercased(), s == "https" || s == "http" else { return nil }
        return target
    }
}
