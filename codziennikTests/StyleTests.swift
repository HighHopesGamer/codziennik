import Testing
import SwiftUI
@testable import codziennik

struct StyleTests {
    @Test func minimalUsesHelveticaRegardlessOfChosenTypeface() {
        for type in TypeStyle.paperCases {
            let style = BoardStyle(palette: .sage, type: type, visual: .minimal, dark: false)
            #expect(style.type == .helvetica)
            #expect(style.clockWeight == .thin)
        }
    }

    @Test func paperKeepsChosenTypefaceAndNeverHelvetica() {
        #expect(BoardStyle(palette: .graphite, type: .serif, visual: .paper, dark: true).type == .serif)
        #expect(BoardStyle(palette: .graphite, type: .helvetica, visual: .paper, dark: false).type == .typewriter)
        #expect(!TypeStyle.paperCases.contains(.helvetica))
    }

    @Test func styleNamesAreTranslated() {
        for lang in ["pl", "en", "de"] {
            for v in VisualStyle.allCases {
                #expect(L10n.tr("style.\(v.rawValue)", lang: lang) != "style.\(v.rawValue)")
            }
        }
        #expect(L10n.tr("style.minimal", lang: "pl") == "Minimalistyczny")
    }
}

struct LayoutAndWidgetTests {
    @Test func newsGetsMostOfTheBoard() {
        let s = BoardView.verticalShares
        #expect(abs(s.clock + s.weather + s.news - 1) < 0.0001)
        #expect(s.news > 0.5)
    }

    @Test func clearWidgetHintIsTranslated() {
        for lang in ["pl", "en", "de"] {
            #expect(L10n.tr("widget.clear.hint", lang: lang) != "widget.clear.hint")
        }
    }
}
