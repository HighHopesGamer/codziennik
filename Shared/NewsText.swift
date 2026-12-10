import Foundation

/// Czyszczenie tekstu z RSS: nagłówek i jedno krótkie zdanie (port `server/app/text.py`).
nonisolated enum NewsText {
    private static func re(_ pattern: String, _ options: NSRegularExpression.Options = []) -> NSRegularExpression {
        // Wzorce są stałe i sprawdzone testami.
        try! NSRegularExpression(pattern: pattern, options: options)
    }

    private static let tag = re("<[^>]+>")
    private static let whitespace = re("\\s+")
    /// Koniec zdania: . ! ? po literze, cyfrze, nawiasie lub cudzysłowie, potem spacja i wielka litera / cyfra / cudzysłów.
    private static let sentenceEnd = re("(?<=[\\w\\)\"”»%][.!?])\\s+(?=[\"„«(A-ZĄĆĘŁŃÓŚŹŻ0-9])")
    private static let abbreviations = ["ok.", "m.in.", "tzw.", "np.", "godz.", "proc.", "tys.", "mln.", "mld.", "ul.",
        "al.", "dr.", "prof.", "św.", "gen.", "płk.", "ks.", "r.", "w.", "tj.", "itd.", "itp.", "nr.", "pt.", "zł.",
        "min.", "max.", "ds.", "im.", "wg.", "tel.", "zob.", "dot.", "ang.", "red.", "pkt.", "art.", "ust.", "poz.",
        "sp.", "o.o.", "s.a.", "mies.", "woj.", "pow.", "gm."]
    private static let initial = re("(?<!\\w)\\w\\.$")
    private static let prefixTag = re("^\\s*\\[[^\\]]{1,30}\\]\\s*")
    private static let junk = re("(Czytaj (więcej|dalej)|Zobacz (też|także|wideo)|Więcej informacji|Artykuł .* pochodzi z|"
        + "The post .* appeared first on|Wpis .* pojawił się po raz pierwszy).*$", [.caseInsensitive, .dotMatchesLineSeparators])
    private static let nonWord = re("[^\\w]+")

    static func replace(_ regex: NSRegularExpression, in text: String, with template: String) -> String {
        regex.stringByReplacingMatches(in: text, range: NSRange(text.startIndex..., in: text), withTemplate: template)
    }

    static func clean(_ raw: String?) -> String {
        guard let raw, !raw.isEmpty else { return "" }
        var text = replace(tag, in: raw, with: " ")
        text = HTMLEntities.decode(HTMLEntities.decode(text))
        text = text.replacingOccurrences(of: "\u{00A0}", with: " ").replacingOccurrences(of: "\u{200B}", with: "")
        text = replace(junk, in: text, with: "")
        text = replace(whitespace, in: text, with: " ")
        return text.trimmingCharacters(in: CharacterSet(charactersIn: " -–|"))
    }

    static func cleanTitle(_ raw: String?) -> String {
        replace(prefixTag, in: clean(raw), with: "")
    }

    /// Pierwsze pełne zdanie (min. 40 znaków), przycięte do `limit` na granicy słowa.
    static func firstSentence(_ text: String, limit: Int = 170) -> String {
        guard !text.isEmpty else { return "" }
        var parts: [String] = []
        var start = text.startIndex
        for m in sentenceEnd.matches(in: text, range: NSRange(text.startIndex..., in: text)) {
            guard let r = Range(m.range, in: text) else { continue }
            parts.append(String(text[start..<r.lowerBound]))
            start = r.upperBound
        }
        parts.append(String(text[start...]))

        var sentence = ""
        for part in parts {
            sentence = sentence.isEmpty ? part : "\(sentence) \(part)"
            let lower = sentence.lowercased()
            if sentence.count >= 40, !abbreviations.contains(where: { lower.hasSuffix($0) }),
               initial.firstMatch(in: sentence, range: NSRange(sentence.startIndex..., in: sentence)) == nil {
                break
            }
        }
        if sentence.count > limit {
            var cut = String(sentence.prefix(limit - 1))
            if let space = cut.lastIndex(of: " ") { cut = String(cut[..<space]) }
            while let last = cut.last, ",;:–-… ".contains(last) { cut.removeLast() }
            sentence = cut + "…"
        }
        return sentence
    }

    static func normalizeTitle(_ title: String) -> String {
        replace(nonWord, in: title.lowercased(), with: " ").trimmingCharacters(in: .whitespaces)
    }

    /// Opis, który tylko powtarza tytuł, pomijamy.
    static func isRedundant(_ summary: String, title: String) -> Bool {
        let a = normalizeTitle(summary), b = normalizeTitle(title)
        return a.isEmpty || a.hasPrefix(String(b.prefix(60))) || b.hasPrefix(String(a.prefix(60)))
    }

    // MARK: Pepper (okazje)

    private static let dealHead = re("^\\s*<strong>(.*?)</strong>", [.caseInsensitive, .dotMatchesLineSeparators])
    static let dealHeat = re("^-?\\d+°\\s*[-–]\\s*")
    private static let price = re("(\\d)\\s*zł", .caseInsensitive)
    private static let htmlFragment = re("<[a-zA-Z/][^>]*(>|$)")
    private static let markerRun = re("\\s*\u{0}[\\s\u{0}]*")
    private static let markerAfterPunct = re("([:,;.!?])\u{0}")

    /// Zamienia punktory i symbole emoji (✔️, ⭐️, •) na przecinki, bez podwójnych separatorów.
    static func bulletsToCommas(_ text: String) -> String {
        var scalars = String.UnicodeScalarView()
        for s in text.unicodeScalars {
            let isSymbol = s.properties.generalCategory == .otherSymbol && s.value >= 0x2000
            if isSymbol || "•▪●".unicodeScalars.contains(s) || s.value == 0xFE0F || s.value == 0x200D {
                scalars.append("\u{0}")
            } else {
                scalars.append(s)
            }
        }
        var out = String(scalars)
        out = replace(htmlFragment, in: out, with: "")
        out = replace(markerRun, in: out, with: "\u{0}")
        out = replace(markerAfterPunct, in: out, with: "$1 ")
        out = out.replacingOccurrences(of: "\u{0}", with: ", ")
        return out.trimmingCharacters(in: CharacterSet(charactersIn: " ,;-–·"))
    }

    /// Pepper: opis zaczyna się od <strong>cena - sklep</strong>; robimy z tego „cena · sklep · pierwsze zdanie”.
    static func dealSummary(_ raw: String) -> String {
        var raw = raw
        var head = ""
        if let m = dealHead.firstMatch(in: raw, range: NSRange(raw.startIndex..., in: raw)),
           let whole = Range(m.range, in: raw), let inner = Range(m.range(at: 1), in: raw) {
            head = clean(String(raw[inner]))
            raw = String(raw[whole.upperBound...])
            var parts = head.components(separatedBy: " - ")
            if parts.count > 2 { parts = [parts[0], parts[1...].joined(separator: " - ")] }
            parts = parts.map { $0.trimmingCharacters(in: .whitespaces) }
            parts[0] = replace(price, in: parts[0], with: "$1 zł")
            head = parts.filter { !$0.isEmpty }.joined(separator: " · ")
        }
        let rest = firstSentence(bulletsToCommas(clean(raw)), limit: 120)
        head = head.trimmingCharacters(in: CharacterSet(charactersIn: " ·-–"))
        if !head.isEmpty, !rest.isEmpty { return "\(head) · \(rest)" }
        return head.isEmpty ? rest : head
    }
}

/// Dekodowanie encji HTML bez WebKitu (działa też w widgecie, poza wątkiem głównym).
nonisolated enum HTMLEntities {
    private static let named: [String: String] = [
        "amp": "&", "lt": "<", "gt": ">", "quot": "\"", "apos": "'", "nbsp": "\u{00A0}", "shy": "",
        "ndash": "–", "mdash": "—", "hellip": "…", "laquo": "«", "raquo": "»", "bdquo": "„", "ldquo": "“",
        "rdquo": "”", "lsquo": "‘", "rsquo": "’", "sbquo": "‚", "middot": "·", "bull": "•", "deg": "°",
        "euro": "€", "pound": "£", "copy": "©", "reg": "®", "trade": "™", "times": "×", "minus": "−",
        "frac12": "½", "sect": "§", "para": "¶", "zwj": "\u{200D}", "zwnj": "\u{200C}", "thinsp": "\u{2009}",
        "ensp": "\u{2002}", "emsp": "\u{2003}", "prime": "′", "Prime": "″", "plusmn": "±", "iexcl": "¡", "iquest": "¿",
        "oacute": "ó", "Oacute": "Ó", "eacute": "é", "Eacute": "É", "aacute": "á", "Aacute": "Á", "iacute": "í",
        "uacute": "ú", "ouml": "ö", "Ouml": "Ö", "uuml": "ü", "Uuml": "Ü", "auml": "ä", "Auml": "Ä", "szlig": "ß",
        "ccedil": "ç", "egrave": "è", "agrave": "à", "ntilde": "ñ", "atilde": "ã", "otilde": "õ", "ecirc": "ê",
        "acirc": "â", "ocirc": "ô", "aring": "å", "oslash": "ø", "aelig": "æ", "scaron": "š", "Scaron": "Š",
        "ccaron": "č", "zcaron": "ž", "Zcaron": "Ž",
    ]

    static func decode(_ text: String) -> String {
        guard text.contains("&") else { return text }
        var out = ""
        out.reserveCapacity(text.count)
        var i = text.startIndex
        while i < text.endIndex {
            let c = text[i]
            if c == "&", let semi = text[i...].prefix(12).firstIndex(of: ";") {
                let name = text[text.index(after: i)..<semi]
                if let value = entity(String(name)) {
                    out += value
                    i = text.index(after: semi)
                    continue
                }
            }
            out.append(c)
            i = text.index(after: i)
        }
        return out
    }

    private static func entity(_ name: String) -> String? {
        if name.hasPrefix("#") {
            let body = name.dropFirst()
            let code = body.lowercased().hasPrefix("x") ? UInt32(body.dropFirst(), radix: 16) : UInt32(body)
            return code.flatMap(Unicode.Scalar.init).map { String(Character($0)) }
        }
        return named[name]
    }
}
