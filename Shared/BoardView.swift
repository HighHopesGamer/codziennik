import SwiftUI

/// Tablica: ok. 20% zegar, 20% pogoda, 60% trzy bloki wiadomości. Na szerokim polu (iPad,
/// widget „bardzo duży”, poziomo) te same proporcje układają się w kolumny.
struct BoardView: View {
    /// `compact` = średni widget: tylko zegar i pogoda (wiadomości byłyby nieczytelne).
    enum Density { case full, compact }

    let snapshot: BoardSnapshot
    let date: Date
    let topics: [String]
    let style: BoardStyle
    var density: Density = .full
    /// Układ: zegar + pogoda + 3 wiadomości, pogoda + 4 albo 5 wiadomości.
    var layout: BoardLayout = .current
    /// Dokąd prowadzi stuknięcie w wiadomość (widget: deep link do aplikacji).
    var link: (NewsItem) -> URL? = { URL(string: $0.url) }
    /// Dokąd prowadzi stuknięcie w zegar i pogodę (tylko widget; w aplikacji bez linków).
    var clockLink: URL?
    /// Zamiast linku: przycisk systemowy owinięty wokół zegara (widget na iOS 27).
    var clockButton: ((AnyView) -> AnyView)?
    var weatherLink: URL?
    /// Nieużywane (zegar zawsze pokazuje `date`); zostawione dla zgodności wywołań.
    var liveClock = true
    /// Przesunięcie rotacji (przycisk ↻ w aplikacji), wspólne z widgetem.
    var offset: Int = BoardSettings.storyOffset

    /// Udziały wysokości w układzie pionowym: zegar, pogoda, wiadomości.
    static let verticalShares: (clock: CGFloat, weather: CGFloat, news: CGFloat) = (0.2, 0.2, 0.6)

    static func shares(_ layout: BoardLayout) -> (clock: CGFloat, weather: CGFloat, news: CGFloat) {
        switch layout {
        case .clockWeather: verticalShares
        case .weather: (0, 0.2, 0.8)
        case .news: (0, 0, 1)
        }
    }

    private var languageCode: String { L10n.code }
    private var locale: Locale { L10n.locale }

    var body: some View {
        GeometryReader { geo in
            let wide = geo.size.width > geo.size.height * 1.3
            let pad = max(10, min(geo.size.width, geo.size.height) * 0.04)
            Group {
                if density == .compact {
                    HStack(spacing: 0) {
                        clock(width: geo.size.width * 0.5 - pad, height: geo.size.height - pad * 2)
                            .frame(width: geo.size.width * 0.5 - pad)
                        rule(vertical: true)
                        weather(width: geo.size.width * 0.5 - pad - 14, height: geo.size.height - pad * 2)
                    }
                } else if wide {
                    wideLayout(size: geo.size, pad: pad)
                } else {
                    // Dodatkowy margines na dole, żeby ostatnia wiadomość nie dotykała krawędzi.
                    let h = geo.size.height - pad * 2.6
                    let share = Self.shares(layout)
                    let w = geo.size.width - pad * 2
                    VStack(spacing: 0) {
                        if layout.showsClock {
                            clock(width: w, height: h * share.clock)
                                .frame(height: h * share.clock)
                        }
                        if layout.showsWeather {
                            weather(width: w, height: h * share.weather)
                                .frame(height: h * share.weather)
                            rule(vertical: false)
                        }
                        let newsHeight = h * share.news - (layout.showsWeather ? 9 : 0)
                        news(width: w, height: newsHeight)
                            .frame(height: newsHeight)
                    }
                    .padding(.bottom, pad * 0.6)
                }
            }
            .padding(pad)
        }
        .foregroundStyle(style.ink)
        .environment(\.locale, locale)
    }

    /// Szerokie pole (iPad, „bardzo duży” widget, poziomo): segmenty w kolumnach.
    @ViewBuilder
    private func wideLayout(size: CGSize, pad: CGFloat) -> some View {
        let h = size.height - pad * 2
        switch layout {
        case .clockWeather:
            HStack(spacing: 0) {
                clock(width: size.width * 0.25 - pad, height: h)
                    .frame(width: size.width * 0.25 - pad)
                rule(vertical: true)
                weather(width: size.width * 0.25 - pad, height: h)
                    .frame(width: size.width * 0.25 - pad)
                rule(vertical: true)
                news(width: size.width * 0.5 - pad, height: h)
            }
        case .weather:
            HStack(spacing: 0) {
                weather(width: size.width * 0.3 - pad, height: h)
                    .frame(width: size.width * 0.3 - pad)
                rule(vertical: true)
                news(width: size.width * 0.7 - pad - 14, height: h)
            }
        case .news:
            news(width: size.width - pad * 2, height: h)
        }
    }

    /// Odstęp między segmentami (bez linii – czysty, minimalistyczny układ).
    private func rule(vertical: Bool) -> some View {
        Color.clear
            .frame(width: vertical ? 14 : nil, height: vertical ? nil : 9)
            .accessibilityHidden(true)
    }

    // MARK: Zegar

    @ViewBuilder
    private func linked(_ url: URL?, @ViewBuilder content: () -> some View) -> some View {
        if let url {
            Link(destination: url) { content().contentShape(.rect) }
                .buttonStyle(.plain)
        } else {
            content()
        }
    }

    @ViewBuilder
    private func clock(width: CGFloat, height: CGFloat) -> some View {
        if let clockButton {
            clockButton(AnyView(clockContent(width: width, height: height).contentShape(.rect)))
        } else {
            linked(clockLink) { clockContent(width: width, height: height) }
        }
    }

    private func weather(width: CGFloat, height: CGFloat) -> some View {
        linked(weatherLink) { weatherContent(width: width, height: height) }
    }

    private func clockContent(width: CGFloat, height: CGFloat) -> some View {
        let size = max(18, min(height * 0.66, width * (density == .compact ? 0.3 : 0.26)))
        return VStack(spacing: height * 0.02) {
            // Widget dostaje osobny wpis na każdą minutę, aplikacja – TimelineView, więc wystarczy zwykły tekst.
            Text(date.formatted(.dateTime.hour().minute().locale(locale)))
            .font(style.type.font(size: size, weight: style.clockWeight))
            .monospacedDigit()
            .minimumScaleFactor(0.4)
            .lineLimit(1)
            .contentTransition(.numericText())

            Text(date.formatted(.dateTime.weekday(.wide).day().month(.wide).locale(locale)))
                .font(style.type.font(size: max(10, size * 0.2)))
                .textCase(.lowercase)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityElement(children: .combine)
    }

    // MARK: Pogoda

    @ViewBuilder
    private func weatherContent(width: CGFloat, height: CGFloat) -> some View {
        if let w = snapshot.weather {
            let big = max(16, min(height * 0.5, width * 0.2))
            let small = max(9, min(big * 0.3, 17))
            let narrow = width < height * 1.6
            Group {
                if narrow {
                    VStack(spacing: small * 0.5) {
                        HStack(spacing: big * 0.2) {
                            Image(systemName: w.condition.symbol(isDay: w.isDay))
                                .font(.system(size: big * 0.7, weight: .light))
                            temperatureText(w.temperature, size: big)
                        }
                        weatherDetails(w, size: small, centered: true)
                    }
                } else {
                    HStack(spacing: big * 0.35) {
                        Image(systemName: w.condition.symbol(isDay: w.isDay))
                            .font(.system(size: big * 0.85, weight: .light))
                        temperatureText(w.temperature, size: big)
                        weatherDetails(w, size: small, centered: false)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .accessibilityElement(children: .combine)
        } else {
            placeholder(L10n.tr("weather.loading"), size: 13)
        }
    }

    private func temperatureText(_ value: Double, size: CGFloat) -> some View {
        Text(Self.degrees(value))
            .font(style.type.font(size: size))
            .monospacedDigit()
            .lineLimit(1)
            .minimumScaleFactor(0.5)
    }

    private func weatherDetails(_ w: WeatherSnapshot, size: CGFloat, centered: Bool) -> some View {
        VStack(alignment: centered ? .center : .leading, spacing: size * 0.25) {
            Text(w.condition.title + (w.placeName.isEmpty ? "" : " · \(w.placeName)"))
                .font(style.type.font(size: size * 1.05, weight: .semibold))
            Text(L10n.tr("weather.highLow", Self.degrees(w.high), Self.degrees(w.low)))
                .font(style.type.font(size: size))
            if density == .full {
                Text(L10n.tr("weather.details", Self.windText(w.windSpeed), w.precipitationChance))
                    .font(style.type.font(size: size * 0.9))
                    .opacity(0.8)
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.6)
        .multilineTextAlignment(centered ? .center : .leading)
    }

    static func degrees(_ value: Double) -> String {
        let rounded = Int(value.rounded())
        return "\(rounded == 0 ? 0 : rounded)°"
    }

    static func windText(_ kmh: Double) -> String { "\(Int(kmh.rounded())) km/h" }

    // MARK: Wiadomości

    private func news(width: CGFloat, height: CGFloat) -> some View {
        let shown = topics
        let blockHeight = (height - CGFloat(shown.count - 1) * 9) / CGFloat(max(shown.count, 1))
        return VStack(spacing: 0) {
            ForEach(Array(shown.enumerated()), id: \.offset) { index, topic in
                if index > 0 { rule(vertical: false) }
                newsBlock(topic: topic, width: width, height: blockHeight)
                    .frame(height: blockHeight)
            }
        }
    }

    private func articleText(_ item: NewsItem, base: CGFloat, height: CGFloat, summaryLines: Int) -> some View {
        VStack(alignment: .leading, spacing: base * 0.22) {
            Text(item.title)
                .font(style.type.font(size: base * 1.08, weight: .semibold))
                .lineLimit(height > base * 6 ? 3 : 2)
                .minimumScaleFactor(0.85)
                .fixedSize(horizontal: false, vertical: true)
            if summaryLines > 0, !item.summary.isEmpty {
                Text(item.summary)
                    .font(style.type.font(size: base * 0.86))
                    .lineLimit(summaryLines)
                    .opacity(0.85)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    @ViewBuilder
    private func newsBlock(topic: String, width: CGFloat, height: CGFloat) -> some View {
        let label = TopicCatalog.shared.topic(topic)?.name.value(for: languageCode) ?? topic
        let base = max(10, min(height * 0.17, width * 0.042, 26))
        let item = snapshot.item(for: topic, at: date, offset: offset)
        let content = VStack(alignment: .leading, spacing: base * 0.22) {
            HStack(alignment: .firstTextBaseline) {
                Text(label.uppercased(with: locale))
                    .font(style.type.font(size: base * 0.72, weight: .semibold))
                    .tracking(base * 0.08)
                    .lineLimit(1)
                Spacer(minLength: 6)
                if let item {
                    Text(Self.footer(item, now: date, locale: locale))
                        .font(style.type.font(size: base * 0.66))
                        .opacity(0.75)
                        .lineLimit(1)
                }
            }
            if let item {
                // Streszczenie tylko wtedy, gdy zmieści się w całości w bloku.
                ViewThatFits(in: .vertical) {
                    articleText(item, base: base, height: height, summaryLines: height > base * 7.5 ? 3 : 2)
                    articleText(item, base: base, height: height, summaryLines: 1)
                    articleText(item, base: base, height: height, summaryLines: 0)
                    Text(item.title)
                        .font(style.type.font(size: base * 1.08, weight: .semibold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                }
            } else {
                Text(L10n.tr(snapshot.news[topic] == nil ? "loading" : "news.empty"))
                    .font(style.type.font(size: base * 0.9))
                    .opacity(0.7)
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .padding(.top, base * 0.35)
        .clipped()
        .contentShape(.rect)
        .accessibilityElement(children: .combine)

        if let item, let url = link(item) {
            Link(destination: url) { content }
                .buttonStyle(.plain)
        } else {
            content
        }
    }

    static func footer(_ item: NewsItem, now: Date, locale: Locale) -> String {
        let formatter = RelativeDateTimeFormatter()
        formatter.locale = locale
        formatter.unitsStyle = .short
        let when = item.publishedDate > now.addingTimeInterval(-60)
            ? L10n.tr("time.now")
            : formatter.localizedString(for: item.publishedDate, relativeTo: now)
        return "\(item.source) · \(when)"
    }

    private func placeholder(_ text: String, size: CGFloat) -> some View {
        Text(text)
            .font(style.type.font(size: size))
            .opacity(0.7)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
