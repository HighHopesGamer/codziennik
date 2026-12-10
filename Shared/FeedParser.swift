import Foundation

/// Surowy wpis z kanału RSS 2.0 / Atom.
nonisolated struct RawFeedEntry: Sendable, Equatable {
    var title = ""
    var link = ""
    var date: Date?
    var summary = ""
    var content = ""
}

/// Prosty parser RSS 2.0 i Atom oparty na `XMLParser` (strumieniowy, mało pamięci – nadaje się do widgetu).
nonisolated final class FeedParser: NSObject, XMLParserDelegate {
    private var entries: [RawFeedEntry] = []
    private var current: RawFeedEntry?
    private var text = ""

    static func parse(_ data: Data) -> [RawFeedEntry] {
        let delegate = FeedParser()
        let parser = XMLParser(data: data)
        parser.delegate = delegate
        parser.shouldResolveExternalEntities = false
        parser.parse()
        // Przy błędzie składni zostają wpisy odczytane do tego miejsca.
        return delegate.entries
    }

    func parser(_ parser: XMLParser, didStartElement name: String, namespaceURI: String?,
                qualifiedName: String?, attributes: [String: String] = [:]) {
        let element = name.lowercased()
        if element == "item" || element == "entry" {
            current = RawFeedEntry()
        } else if current != nil {
            // Atom: <link rel="alternate" href="…"/>
            if element == "link", let href = attributes["href"],
               (attributes["rel"] ?? "alternate") == "alternate", current?.link.isEmpty == true {
                current?.link = href
            }
        }
        text = ""
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        if current != nil { text += string }
    }

    func parser(_ parser: XMLParser, foundCDATA block: Data) {
        if current != nil, let s = String(data: block, encoding: .utf8) ?? String(data: block, encoding: .isoLatin1) {
            text += s
        }
    }

    func parser(_ parser: XMLParser, didEndElement name: String, namespaceURI: String?, qualifiedName: String?) {
        guard var entry = current else { return }
        let element = name.lowercased()
        if element == "item" || element == "entry" {
            entries.append(entry)
            current = nil
            return
        }
        let value = text.trimmingCharacters(in: .whitespacesAndNewlines)
        switch element {
        case "title" where entry.title.isEmpty:
            entry.title = value
        case "link" where entry.link.isEmpty && !value.isEmpty:
            entry.link = value
        case "pubdate", "published", "dc:date", "updated", "date", "issued":
            if entry.date == nil || element == "pubdate" || element == "published" {
                entry.date = FeedDate.parse(value) ?? entry.date
            }
        case "description", "summary":
            if entry.summary.isEmpty { entry.summary = value }
        case "content:encoded", "content", "encoded":
            if entry.content.isEmpty { entry.content = value }
        case "guid" where entry.link.isEmpty && value.hasPrefix("http"):
            entry.link = value
        default:
            break
        }
        current = entry
        text = ""
    }
}

/// Daty w kanałach: RFC 822 (RSS) i ISO 8601 (Atom).
nonisolated enum FeedDate {
    nonisolated(unsafe) private static let rfc822: [DateFormatter] = [
        "EEE, d MMM yyyy HH:mm:ss Z", "EEE, d MMM yyyy HH:mm:ss zzz", "EEE, d MMM yyyy HH:mm Z",
        "d MMM yyyy HH:mm:ss Z", "EEE, d MMM yyyy HH:mm:ss", "yyyy-MM-dd HH:mm:ss Z", "yyyy-MM-dd HH:mm:ss",
    ].map { format in
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(identifier: "UTC")
        f.dateFormat = format
        return f
    }
    nonisolated(unsafe) private static let iso = ISO8601DateFormatter()
    nonisolated(unsafe) private static let isoFractional: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()
    private static let lock = NSLock()

    static func parse(_ raw: String) -> Date? {
        let s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !s.isEmpty else { return nil }
        return lock.withLock {
            if let d = iso.date(from: s) ?? isoFractional.date(from: s) { return d }
            for f in rfc822 { if let d = f.date(from: s) { return d } }
            return nil
        }
    }
}
