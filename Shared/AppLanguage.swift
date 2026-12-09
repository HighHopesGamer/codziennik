import Foundation

/// Język aplikacji. Automatyczny = język telefonu, jeśli to pl/en/de; w przeciwnym razie polski.
nonisolated enum AppLanguage: String, CaseIterable, Identifiable, Sendable {
    case automatic, pl, en, de

    static let storageKey = "appLanguage"
    static let fallbackCode = "pl"
    static let supportedCodes = ["pl", "en", "de"]

    static var current: AppLanguage {
        AppLanguage(rawValue: AppGroup.defaults.string(forKey: storageKey) ?? "") ?? .automatic
    }

    var id: String { rawValue }

    /// Nazwa w menu – języki zawsze w ich własnym języku.
    var displayName: String {
        switch self {
        case .automatic: return L10n.tr("language.automatic")
        case .pl: return "Polski"
        case .en: return "English"
        case .de: return "Deutsch"
        }
    }

    func resolvedCode(preferredLanguages: [String] = Locale.preferredLanguages) -> String {
        guard self == .automatic else { return rawValue }
        return Self.firstSupported(in: preferredLanguages)
    }

    static func firstSupported(in preferredLanguages: [String]) -> String {
        for identifier in preferredLanguages {
            let code = Locale(identifier: identifier).language.languageCode?.identifier ?? identifier
            if supportedCodes.contains(code) { return code }
        }
        return fallbackCode
    }
}

/// Tłumaczenia z `Shared/Localizable.xcstrings` w języku wybranym w aplikacji, bez restartu.
nonisolated enum L10n {
    private final class BundleToken {}

    static var code: String { AppLanguage.current.resolvedCode() }
    static var locale: Locale { locale(for: code) }

    /// Locale do formatowania: język aplikacji + region telefonu (format godziny 12/24 h itp.).
    static func locale(for code: String) -> Locale {
        let region = Locale.current.region?.identifier
        switch code {
        case "pl": return Locale(identifier: "pl_\(region ?? "PL")")
        case "en": return Locale(identifier: "en_\(region ?? "GB")")
        case "de": return Locale(identifier: "de_\(region ?? "DE")")
        default: return Locale(identifier: code)
        }
    }

    static func bundle(for code: String) -> Bundle {
        let base = Bundle(for: BundleToken.self)
        if let path = base.path(forResource: code, ofType: "lproj"), let bundle = Bundle(path: path) {
            return bundle
        }
        return base
    }

    static func tr(_ key: String, _ args: CVarArg..., lang: String? = nil) -> String {
        let code = lang ?? self.code
        let format = bundle(for: code).localizedString(forKey: key, value: nil, table: "Localizable")
        guard !args.isEmpty else { return format }
        return String(format: format, locale: locale(for: code), arguments: args)
    }
}
