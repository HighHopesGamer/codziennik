import SwiftUI

/// Dwukolorowa paleta „papier + tusz” w stylu e-ink / maszynopisu. Pastelowe odcienie,
/// osobne wartości dla trybu jasnego i ciemnego.
nonisolated enum InkPalette: String, CaseIterable, Identifiable, Sendable {
    case graphite, sepia, sage, lavender, powder

    static let storageKey = "inkPalette"
    static var current: InkPalette { InkPalette(rawValue: AppGroup.defaults.string(forKey: storageKey) ?? "") ?? .graphite }

    var id: String { rawValue }

    var title: String { L10n.tr("palette.\(rawValue)") }

    /// (papier, tusz)
    func colors(dark: Bool) -> (paper: Color, ink: Color) {
        switch (self, dark) {
        case (.graphite, false): return (Color(hex: 0xF3F0E8), Color(hex: 0x2F2E2B))
        case (.graphite, true):  return (Color(hex: 0x1C1B19), Color(hex: 0xE4DFD3))
        case (.sepia, false):    return (Color(hex: 0xF4EADA), Color(hex: 0x5B4631))
        case (.sepia, true):     return (Color(hex: 0x221C15), Color(hex: 0xEAD9BD))
        case (.sage, false):     return (Color(hex: 0xE7EEE4), Color(hex: 0x2E4A3A))
        case (.sage, true):      return (Color(hex: 0x172019), Color(hex: 0xCDE0D0))
        case (.lavender, false): return (Color(hex: 0xEDE9F4), Color(hex: 0x3E3658))
        case (.lavender, true):  return (Color(hex: 0x1D1A26), Color(hex: 0xDAD2EC))
        case (.powder, false):   return (Color(hex: 0xE6EDF3), Color(hex: 0x2B4058))
        case (.powder, true):    return (Color(hex: 0x151B22), Color(hex: 0xCDDCEA))
        }
    }
}

/// Styl wizualny: maszynopis na papierze albo minimalistyczna Helvetica na czystym tle.
nonisolated enum VisualStyle: String, CaseIterable, Identifiable, Sendable {
    case paper, minimal

    static let storageKey = "visualStyle"
    static var current: VisualStyle { VisualStyle(rawValue: AppGroup.defaults.string(forKey: storageKey) ?? "") ?? .paper }

    var id: String { rawValue }
    var title: String { L10n.tr("style.\(rawValue)") }
    var symbol: String { self == .paper ? "doc.plaintext" : "textformat.alt" }

    /// Czyste, lekko ciepłe tło stylu minimalistycznego.
    func background(dark: Bool) -> Color { dark ? Color(hex: 0x131314) : Color(hex: 0xFBFBFA) }
}

/// Krój pisma tablicy.
nonisolated enum TypeStyle: String, CaseIterable, Identifiable, Sendable {
    case typewriter, mono, serif, helvetica

    /// Kroje do wyboru w stylu „papier” (Helvetica należy do stylu minimalistycznego).
    static let paperCases: [TypeStyle] = [.typewriter, .mono, .serif]

    static let storageKey = "typeStyle"
    static var current: TypeStyle { TypeStyle(rawValue: AppGroup.defaults.string(forKey: storageKey) ?? "") ?? .typewriter }

    var id: String { rawValue }
    var title: String { L10n.tr("type.\(rawValue)") }

    func font(size: CGFloat, weight: Font.Weight = .regular) -> Font {
        switch self {
        case .typewriter:
            let name = weight == .regular || weight == .light ? "AmericanTypewriter" : "AmericanTypewriter-Semibold"
            return .custom(name, fixedSize: size)
        case .mono:
            return .system(size: size, weight: weight, design: .monospaced)
        case .serif:
            return .system(size: size, weight: weight, design: .serif)
        case .helvetica:
            let name = switch weight {
            case .ultraLight: "HelveticaNeue-UltraLight"
            case .thin: "HelveticaNeue-Thin"
            case .light: "HelveticaNeue-Light"
            case .regular: "HelveticaNeue"
            case .bold, .heavy, .black: "HelveticaNeue-Bold"
            default: "HelveticaNeue-Medium"
            }
            return .custom(name, fixedSize: size)
        }
    }
}

/// Komplet stylu przekazywany do widoków tablicy.
nonisolated struct BoardStyle: Sendable {
    var paper: Color
    var ink: Color
    var type: TypeStyle
    var visual: VisualStyle

    init(palette: InkPalette, type: TypeStyle, visual: VisualStyle = .paper, dark: Bool) {
        let c = palette.colors(dark: dark)
        self.visual = visual
        ink = c.ink
        switch visual {
        case .paper:
            paper = c.paper
            self.type = type == .helvetica ? .typewriter : type
        case .minimal:
            paper = visual.background(dark: dark)
            self.type = .helvetica
        }
    }

    /// Waga cyfr zegara: cienka w stylu minimalistycznym.
    var clockWeight: Font.Weight { visual == .minimal ? .thin : .regular }
}

extension Color {
    nonisolated init(hex: UInt32) {
        self.init(red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255)
    }
}
