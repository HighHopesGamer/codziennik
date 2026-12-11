import SwiftUI
import WidgetKit

struct BoardEntry: TimelineEntry {
    let date: Date
    let snapshot: BoardSnapshot
    let topics: [String]
    var layout: BoardLayout = .current
}

struct BoardProvider: TimelineProvider {
    func placeholder(in context: Context) -> BoardEntry {
        BoardEntry(date: .now, snapshot: SampleBoard.snapshot, topics: SampleBoard.topics)
    }

    func getSnapshot(in context: Context, completion: @escaping (BoardEntry) -> Void) {
        let cached = SnapshotStore.load()
        // W galerii widgetów pokazujemy przykład, jeśli nie ma jeszcze danych.
        let useSample = context.isPreview && cached.weather == nil && cached.news.isEmpty
        completion(BoardEntry(date: .now,
                              snapshot: useSample ? SampleBoard.snapshot : cached,
                              topics: useSample ? SampleBoard.topics : BoardSettings.topics))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<BoardEntry>) -> Void) {
        // System daje rozszerzeniu widgetu mało czasu. Jeśli pobieranie trwa dłużej niż `deadline`,
        // pokazujemy ostatnie zapisane dane (zapisuje je też aplikacja), a pobieranie kończy się w tle.
        let once = OnceCompletion(completion)
        Task {
            let snapshot = await SnapshotStore.refresh(location: LocationProvider())
            once.fire(Self.timeline(snapshot, retrySoon: false))
        }
        Task {
            try? await Task.sleep(for: .seconds(Self.deadline))
            once.fire(Self.timeline(SnapshotStore.load(), retrySoon: true))
        }
    }

    static let deadline: Double = 10

    /// Ile minut naprzód przygotowujemy wpisy (zegar). Dłużej niż odstęp odświeżania danych,
    /// żeby zegar szedł dalej, nawet gdy system spóźni się z odświeżeniem.
    static let clockHorizonMinutes = 180

    static func timeline(_ snapshot: BoardSnapshot, retrySoon: Bool, now: Date = .now) -> Timeline<BoardEntry> {
        let topics = BoardSettings.topics
        let calendar = Calendar.current
        let nextHour = calendar.nextDate(after: now, matching: DateComponents(minute: 0, second: 0),
                                         matchingPolicy: .nextTime) ?? now.addingTimeInterval(3600)
        // Zegar w widgecie nie tyka sam: system pokazuje gotowe wpisy, więc dajemy jeden na każdą minutę.
        // Ten sam zrzut danych, zmienia się tylko godzina (i co godzinę rotacja wiadomości).
        var entries = [BoardEntry(date: now, snapshot: snapshot, topics: topics)]
        for date in ClockSchedule.minuteDates(after: now, count: clockHorizonMinutes, calendar: calendar) {
            entries.append(BoardEntry(date: date, snapshot: snapshot, topics: topics))
        }
        // Nowe dane co godzinę; po przekroczeniu czasu próbujemy ponownie za kwadrans.
        let next = retrySoon ? min(now.addingTimeInterval(15 * 60), nextHour) : nextHour.addingTimeInterval(60)
        return Timeline(entries: entries, policy: .after(next))
    }
}

/// Wywołuje completion dokładnie raz (wygrywa pierwszy: pobranie albo limit czasu).
private final class OnceCompletion: @unchecked Sendable {
    private let lock = NSLock()
    private var completion: ((Timeline<BoardEntry>) -> Void)?
    init(_ completion: @escaping (Timeline<BoardEntry>) -> Void) { self.completion = completion }
    func fire(_ timeline: Timeline<BoardEntry>) {
        let c: ((Timeline<BoardEntry>) -> Void)? = lock.withLock { defer { completion = nil }; return completion }
        c?(timeline)
    }
}

struct CodziennikWidgetView: View {
    let entry: BoardEntry
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.widgetFamily) private var family

    var body: some View {
        let dark = AppearanceMode.current.isDark(systemIsDark: colorScheme == .dark)
        let style = BoardStyle(palette: .current, type: .current, visual: .current, dark: dark)
        BoardView(snapshot: entry.snapshot, date: entry.date, topics: entry.topics, style: style,
                  density: family == .systemMedium ? .compact : .full,
                  layout: entry.layout,
                  link: { DeepLink.article($0) })
            .containerBackground(for: .widget) { style.paper }
            .environment(\.colorScheme, dark ? .dark : .light)
    }
}

struct CodziennikWidget: Widget {
    let kind = "CodziennikBoard"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: BoardProvider()) { entry in
            CodziennikWidgetView(entry: entry)
        }
        .configurationDisplayName(L10n.tr("widget.name"))
        .description(L10n.tr("widget.description"))
        .supportedFamilies([.systemMedium, .systemLarge, .systemExtraLarge])  // średni: tylko zegar i pogoda
        .contentMarginsDisabled()
    }
}

#Preview(as: .systemMedium) {
    CodziennikWidget()
} timeline: {
    BoardEntry(date: .now, snapshot: SampleBoard.snapshot, topics: SampleBoard.topics)
}

#Preview(as: .systemLarge) {
    CodziennikWidget()
} timeline: {
    BoardEntry(date: .now, snapshot: SampleBoard.snapshot, topics: SampleBoard.topics)
}
