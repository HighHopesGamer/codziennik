import Foundation
import Testing
@testable import codziennik

@Suite("Języki")
struct LanguageResolutionTests {
    @Test func automaticUsesSupportedPhoneLanguage() {
        #expect(AppLanguage.automatic.resolvedCode(preferredLanguages: ["de-AT", "pl-PL"]) == "de")
        #expect(AppLanguage.automatic.resolvedCode(preferredLanguages: ["en-US"]) == "en")
        #expect(AppLanguage.automatic.resolvedCode(preferredLanguages: ["pl"]) == "pl")
    }

    @Test func automaticSkipsUnsupportedLanguages() {
        #expect(AppLanguage.automatic.resolvedCode(preferredLanguages: ["fr-FR", "en-GB"]) == "en")
    }

    @Test func unsupportedPhoneLanguageFallsBackToPolish() {
        #expect(AppLanguage.automatic.resolvedCode(preferredLanguages: ["fr-FR", "ja-JP"]) == "pl")
        #expect(AppLanguage.automatic.resolvedCode(preferredLanguages: []) == "pl")
    }

    @Test func manualChoiceWins() {
        #expect(AppLanguage.en.resolvedCode(preferredLanguages: ["de-DE"]) == "en")
        #expect(AppLanguage.pl.resolvedCode(preferredLanguages: ["en-US"]) == "pl")
        #expect(AppLanguage.de.resolvedCode(preferredLanguages: ["pl-PL"]) == "de")
    }

    @Test func languageNamesAreInTheirOwnLanguage() {
        #expect(AppLanguage.pl.displayName == "Polski")
        #expect(AppLanguage.en.displayName == "English")
        #expect(AppLanguage.de.displayName == "Deutsch")
    }
}

@Suite("Tłumaczenia")
struct TranslationTests {
    static let keys: [String] = {
        let bundle = Bundle(for: AppModel.self)
        // Klucze z polskiej tabeli (język źródłowy).
        guard let path = bundle.path(forResource: "pl", ofType: "lproj"),
              let table = NSDictionary(contentsOfFile: path + "/Localizable.strings") as? [String: String] else { return [] }
        return Array(table.keys)
    }()

    @Test func catalogIsNotEmpty() {
        #expect(Self.keys.count > 50)
    }

    @Test(arguments: ["pl", "en", "de"])
    func everyKeyIsTranslated(lang: String) {
        for key in Self.keys {
            #expect(L10n.tr(key, lang: lang) != key, "\(lang): \(key)")
        }
    }

    @Test func translationsDifferBetweenLanguages() {
        #expect(L10n.tr("config.topics", lang: "pl") == "Twoje tematy")
        #expect(L10n.tr("config.topics", lang: "en") == "Your topics")
        #expect(L10n.tr("config.topics", lang: "de") == "Deine Themen")
    }

    @Test(arguments: [(1, "1 temat"), (2, "2 tematy"), (4, "4 tematy"), (5, "5 tematów"), (12, "12 tematów"),
                      (22, "22 tematy"), (25, "25 tematów")])
    func polishPlurals(count: Int, expected: String) {
        #expect(L10n.tr("topics.count", count, lang: "pl") == expected)
    }

    @Test(arguments: [(1, "1 topic"), (2, "2 topics"), (5, "5 topics"), (22, "22 topics")])
    func englishPlurals(count: Int, expected: String) {
        #expect(L10n.tr("topics.count", count, lang: "en") == expected)
    }

    @Test(arguments: [(1, "1 Thema"), (2, "2 Themen"), (5, "5 Themen"), (22, "22 Themen")])
    func germanPlurals(count: Int, expected: String) {
        #expect(L10n.tr("topics.count", count, lang: "de") == expected)
    }

    @Test func formatArgumentsWork() {
        #expect(L10n.tr("weather.highLow", "2°", "-1°", lang: "pl") == "maks. 2° · min. -1°")
        #expect(L10n.tr("weather.details", "8 km/h", 12, lang: "en") == "wind 8 km/h · rain 12%")
    }

    @Test func topicNamesFollowLanguage() {
        let t = TopicCatalog.shared.topic("kolarstwo")!
        #expect(t.name.value(for: "pl") == "Kolarstwo")
        #expect(t.name.value(for: "en") == "Cycling")
        #expect(t.name.value(for: "de") == "Radsport")
        #expect(t.name.value(for: "fr") == "Kolarstwo")
    }
}
