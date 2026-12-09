import Foundation

/// Adres serwera Codziennika (ubuntuserver, za Caddy z certyfikatem Let's Encrypt).
/// Klucz API jest w `Shared/Secrets.swift` (poza gitem; wzór: `Secrets.swift.example`).
nonisolated enum ServerConfig {
    static let baseURL = URL(string: "https://78.9.239.191/codziennik/v1/")!

    #if DEBUG
    /// W buildach Debug, gdy serwer publiczny jest niedostępny, próbujemy sieci domowej.
    static let lanURL: URL? = URL(string: "http://192.168.50.231:8787/v1/")
    #else
    static let lanURL: URL? = nil
    #endif

    static var apiKey: String { Secrets.apiKey }
}
