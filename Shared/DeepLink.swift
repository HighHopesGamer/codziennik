import Foundation

/// Linki z widgetu do aplikacji: `codziennik://article?u=<adres artykułu>`.
nonisolated enum DeepLink {
    static let scheme = "codziennik"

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
