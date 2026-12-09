import SwiftUI
import WidgetKit

struct BoardEntry: TimelineEntry {
    let date: Date
    let snapshot: BoardSnapshot
    let topics: [String]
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
        Task {
            let snapshot = await SnapshotStore.refresh(location: LocationProvider())
            let topics = BoardSettings.topics
            let now = Date.now
            let calendar = Calendar.current
            let nextHour = calendar.nextDate(after: now, matching: DateComponents(minute: 0, second: 0),
                                             matchingPolicy: .nextTime) ?? now.addingTimeInterval(3600)
            // Wpis teraz + kolejne pełne godziny (rotacja wiadomości), nowe dane co godzinę.
            var entries = [BoardEntry(date: now, snapshot: snapshot, topics: topics)]
            for h in 0..<3 {
                entries.append(BoardEntry(date: nextHour.addingTimeInterval(Double(h) * 3600),
                                          snapshot: snapshot, topics: topics))
            }
            completion(Timeline(entries: entries, policy: .after(nextHour.addingTimeInterval(60))))
        }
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
        .supportedFamilies([.systemLarge, .systemExtraLarge, .systemMedium])
        .contentMarginsDisabled()
    }
}

#Preview(as: .systemLarge) {
    CodziennikWidget()
} timeline: {
    BoardEntry(date: .now, snapshot: SampleBoard.snapshot, topics: SampleBoard.topics)
}
