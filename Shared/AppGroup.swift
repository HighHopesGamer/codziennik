import Foundation

/// Wspólne ustawienia aplikacji i widgetu (App Group).
nonisolated enum AppGroup {
    static let id = "group.com.bartoszholecko.codziennik"
    static let defaults: UserDefaults = UserDefaults(suiteName: id) ?? .standard

    /// Katalog na pamięć podręczną (ostatnie wiadomości i pogoda) – widoczny dla widgetu.
    static var containerURL: URL {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: id)
            ?? FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
    }
}

/// Tryb wyglądu wybrany przez użytkownika. Domyślnie: automatyczny (zgodny z systemem).
nonisolated enum AppearanceMode: String, CaseIterable, Identifiable, Sendable {
    case automatic, light, dark

    static let storageKey = "appearanceMode"

    static var current: AppearanceMode {
        AppearanceMode(rawValue: AppGroup.defaults.string(forKey: storageKey) ?? "") ?? .automatic
    }

    var id: String { rawValue }

    var title: String {
        switch self {
        case .automatic: return L10n.tr("appearance.automatic")
        case .light: return L10n.tr("appearance.light")
        case .dark: return L10n.tr("appearance.dark")
        }
    }

    var symbol: String {
        switch self {
        case .automatic: return "circle.lefthalf.filled"
        case .light: return "sun.max"
        case .dark: return "moon"
        }
    }

    func isDark(systemIsDark: Bool) -> Bool {
        switch self {
        case .automatic: return systemIsDark
        case .light: return false
        case .dark: return true
        }
    }
}
