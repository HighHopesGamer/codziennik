import AppIntents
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
        Self.load(family: context.family, completion: completion)
    }

    static func load(family: WidgetFamily, completion: @escaping (Timeline<BoardEntry>) -> Void) {
        // System daje rozszerzeniu widgetu mało czasu. Jeśli pobieranie trwa dłużej niż `deadline`,
        // pokazujemy ostatnie zapisane dane (zapisuje je też aplikacja), a pobieranie kończy się w tle.
        let once = OnceCompletion(completion)
        let showsClock = family == .systemMedium || BoardLayout.current.showsClock
        let cached = SnapshotStore.load()
        let manual = BoardSettings.useCurrentLocation ? nil : BoardSettings.manualPlace
        if let age = SnapshotStore.age(of: cached, topics: BoardSettings.topics, place: manual, now: .now),
           age < SnapshotStore.widgetMaxAge {
            once.fire(Self.timeline(cached, retrySoon: false, showsClock: showsClock, dataAge: age))
            return
        }
        Task {
            let snapshot = await SnapshotStore.refresh(location: LocationProvider())
            once.fire(Self.timeline(snapshot, retrySoon: false, showsClock: showsClock))
        }
        Task {
            try? await Task.sleep(for: .seconds(Self.deadline))
            once.fire(Self.timeline(SnapshotStore.load(), retrySoon: true, showsClock: showsClock))
        }
    }

    static let deadline: Double = 10

    static func timeline(_ snapshot: BoardSnapshot, retrySoon: Bool, showsClock: Bool,
                         dataAge: TimeInterval = 0, now: Date = .now) -> Timeline<BoardEntry> {
        let topics = BoardSettings.topics
        let calendar = Calendar.current
        let nextHour = calendar.nextDate(after: now, matching: DateComponents(minute: 0, second: 0),
                                         matchingPolicy: .nextTime) ?? now.addingTimeInterval(3600)
        // Zegar w widgecie nie tyka sam: system pokazuje gotowe wpisy, więc dajemy jeden na każdą minutę.
        // Ten sam zrzut danych, zmienia się tylko godzina (i co godzinę rotacja wiadomości).
        let entries = ([now] + ClockSchedule.entryDates(after: now, showsClock: showsClock, calendar: calendar))
            .map { BoardEntry(date: $0, snapshot: snapshot, topics: topics) }
        // Z zegarem odświeżamy, zanim skończą się minuty; bez zegara co godzinę.
        // Po przekroczeniu czasu próbujemy ponownie za kwadrans.
        let regular = showsClock ? now.addingTimeInterval(max(60, Double(ClockSchedule.clockRefreshMinutes) * 60 - dataAge))
                                 : nextHour.addingTimeInterval(60)
        let next = retrySoon ? min(now.addingTimeInterval(15 * 60), nextHour) : regular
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

// MARK: iOS 27: aplikacja otwierana stuknięciem w zegar

/// Ustawienie widgetu „Stuknięcie w zegar”. Adresów aplikacji Zegar iOS nie udostępnia innym aplikacjom,
/// więc użytkownik wskazuje ją raz, a otwiera ją system (`RunSystemShortcutIntent`).
@available(iOS 27.0, *)
struct BoardConfigurationIntent: WidgetConfigurationIntent {
    static let title: LocalizedStringResource = "widget.name"
    static let description = IntentDescription("widget.description")

    @Parameter(title: "widget.clockAction")
    var clockAction: SystemShortcut?
}

@available(iOS 27.0, *)
struct ConfiguredEntry: TimelineEntry {
    let board: BoardEntry
    let configuration: BoardConfigurationIntent
    var date: Date { board.date }
}

@available(iOS 27.0, *)
struct ConfiguredProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> ConfiguredEntry {
        ConfiguredEntry(board: BoardProvider().placeholder(in: context), configuration: BoardConfigurationIntent())
    }

    func snapshot(for configuration: BoardConfigurationIntent, in context: Context) async -> ConfiguredEntry {
        await withCheckedContinuation { continuation in
            BoardProvider().getSnapshot(in: context) {
                continuation.resume(returning: ConfiguredEntry(board: $0, configuration: configuration))
            }
        }
    }

    func timeline(for configuration: BoardConfigurationIntent, in context: Context) async -> Timeline<ConfiguredEntry> {
        let family = context.family
        return await withCheckedContinuation { continuation in
            BoardProvider.load(family: family) { timeline in
                continuation.resume(returning: Timeline(
                    entries: timeline.entries.map { ConfiguredEntry(board: $0, configuration: configuration) },
                    policy: timeline.policy))
            }
        }
    }
}

@available(iOS 27.0, *)
struct ConfiguredWidgetView: View {
    let entry: ConfiguredEntry

    var body: some View {
        if let action = entry.configuration.clockAction {
            CodziennikWidgetView(entry: entry.board, clockButton: { label in
                AnyView(Button(intent: RunSystemShortcutIntent(shortcut: action)) { label }.buttonStyle(.plain))
            })
        } else {
            // Nic nie wybrano: stuknięcie otwiera aplikację z krótką instrukcją.
            CodziennikWidgetView(entry: entry.board, clockLink: DeepLink.clockHelp)
        }
    }
}

struct CodziennikWidgetView: View {
    let entry: BoardEntry
    var clockLink: URL?
    var clockButton: ((AnyView) -> AnyView)?
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.widgetFamily) private var family

    var body: some View {
        let dark = AppearanceMode.current.isDark(systemIsDark: colorScheme == .dark)
        let style = BoardStyle(palette: .current, type: .current, visual: .current, dark: dark)
        BoardView(snapshot: entry.snapshot, date: entry.date, topics: entry.topics, style: style,
                  density: family == .systemMedium ? .compact : .full,
                  layout: entry.layout,
                  link: { DeepLink.article($0) },
                  clockLink: clockLink,
                  clockButton: clockButton,
                  weatherLink: DeepLink.weather)
            .containerBackground(for: .widget) { style.paper }
            .environment(\.colorScheme, dark ? .dark : .light)
    }
}

struct CodziennikWidget: Widget {
    let kind = "CodziennikBoard"

    var body: some WidgetConfiguration {
        if #available(iOS 27.0, *) {
            return AppIntentConfiguration(kind: kind, intent: BoardConfigurationIntent.self,
                                          provider: ConfiguredProvider()) { entry in
                ConfiguredWidgetView(entry: entry)
            }
            .boardOptions()
        } else {
            return StaticConfiguration(kind: kind, provider: BoardProvider()) { entry in
                CodziennikWidgetView(entry: entry)
            }
            .boardOptions()
        }
    }
}

private extension WidgetConfiguration {
    func boardOptions() -> some WidgetConfiguration {
        configurationDisplayName(L10n.tr("widget.name"))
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
