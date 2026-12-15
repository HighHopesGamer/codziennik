import Foundation

/// Linki z widgetu do aplikacji: `codziennik://article?u=<adres artykułu>`, `codziennik://clock`, `codziennik://weather`.
/// Widget może otworzyć tylko własną aplikację, więc to ona przekazuje stuknięcie dalej.
nonisolated enum DeepLink {
    static let scheme = "codziennik"

    /// Stuknięcie w pogodę: aplikacja przekazuje je do systemowej Pogody.
    static let weather = URL(string: "\(scheme)://weather")!
    /// Stuknięcie w zegar, gdy w ustawieniach widgetu nie wybrano aplikacji: pokazujemy instrukcję.
    /// (Adresy `clock-…` aplikacji Zegar iOS otwiera tylko aplikacjom Apple.)
    static let clockHelp = URL(string: "\(scheme)://clock")!

    /// Dokąd prowadzi link z widgetu: artykuł albo Pogoda. Nieznane linki dają `nil`.
    static func target(from url: URL) -> URL? {
        url == weather ? URL(string: "weather://") : articleURL(from: url)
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
