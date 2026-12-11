import SwiftUI

/// Ekran główny: konfiguracja treści widgetu + podgląd tablicy, zębatka w prawym górnym rogu.
struct ContentView: View {
    @State private var model = AppModel()
    @AppStorage(AppearanceMode.storageKey, store: AppGroup.defaults) private var mode: AppearanceMode = .automatic
    @AppStorage(AppLanguage.storageKey, store: AppGroup.defaults) private var language: AppLanguage = .automatic
    @AppStorage(InkPalette.storageKey, store: AppGroup.defaults) private var palette: InkPalette = .graphite
    @AppStorage(TypeStyle.storageKey, store: AppGroup.defaults) private var type: TypeStyle = .typewriter
    @AppStorage(VisualStyle.storageKey, store: AppGroup.defaults) private var visual: VisualStyle = .paper

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.horizontalSizeClass) private var hSize

    @State private var showSettings = false
    @State private var showFullScreen = false
    @State private var pickingSlot: PickerSlot?
    @State private var showLocation = false

    struct PickerSlot: Identifiable { let id: Int }

    private var style: BoardStyle {
        BoardStyle(palette: palette, type: type, visual: visual, dark: mode.isDark(systemIsDark: colorScheme == .dark))
    }

    var body: some View {
        GeometryReader { geo in
            let wide = geo.size.width >= 700 || (geo.size.width > geo.size.height && geo.size.width >= 560)
            ZStack {
                style.paper.ignoresSafeArea()
                VStack(spacing: 0) {
                    header
                    if wide {
                        HStack(alignment: .top, spacing: 20) {
                            ScrollView {
                                VStack(alignment: .leading, spacing: 22) {
                                    layoutSection
                                    configuration
                                }
                            }
                                .frame(width: min(400, geo.size.width * 0.42))
                                .scrollIndicators(.hidden)
                            preview
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                                .padding(.bottom, 16)
                        }
                        .padding(.horizontal, 20)
                    } else {
                        ScrollView {
                            VStack(spacing: 22) {
                                layoutSection
                                preview
                                    .frame(height: min(geo.size.width * 1.05, 460))
                                configuration
                            }
                            .padding(.horizontal, 16)
                            .padding(.bottom, 24)
                        }
                        .scrollIndicators(.hidden)
                    }
                }
            }
        }
        .foregroundStyle(style.ink)
        .tint(style.ink)
        .id(language)  // zmiana języka od razu, bez restartu
        .environment(\.locale, L10n.locale)
        .task {
            mode.apply()
            model.requestLocationIfNeeded()
            await model.refresh()
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { Task { await model.refresh() } }
            if phase == .background { SnapshotStore.reloadWidgets() }
        }
        .onChange(of: mode) { _, new in new.apply(); SnapshotStore.reloadWidgets() }
        .onChange(of: language) { _, _ in Task { await model.refresh(force: true) } }
        .onChange(of: palette) { _, _ in SnapshotStore.reloadWidgets() }
        .onChange(of: type) { _, _ in SnapshotStore.reloadWidgets() }
        .onChange(of: visual) { _, _ in SnapshotStore.reloadWidgets() }
        .sheet(item: $pickingSlot) { slot in
            TopicPickerView(selected: model.topics, slot: slot.id, style: style) { id in
                model.setTopic(id, at: slot.id)
            }
        }
        .sheet(isPresented: $showLocation) {
            LocationPickerView(model: model, style: style)
        }
        .fullScreenCover(isPresented: Binding(get: { model.needsOnboarding }, set: { _ in })) {
            OnboardingView(style: style) { ids in model.finishOnboarding(with: ids) }
        }
        .fullScreenCover(isPresented: $showFullScreen) {
            FullScreenBoard(model: model, style: style)
        }
    }

    // MARK: Nagłówek

    private var header: some View {
        HStack(spacing: 14) {
            Text("codziennik")
                .font(style.type.font(size: 28, weight: .semibold))
                .accessibilityAddTraits(.isHeader)
            Spacer()
            Button { model.showOtherStories() } label: {
                Image(systemName: "arrow.clockwise")
                    .font(.title3)
                    .rotationEffect(.degrees(Double(model.storyOffset) * 360))
                    .animation(.easeInOut(duration: 0.5), value: model.storyOffset)
                    .frame(width: 44, height: 44)
            }
            .accessibilityLabel(L10n.tr("refresh.next"))
            Button { showFullScreen = true } label: {
                Image(systemName: "arrow.up.left.and.arrow.down.right")
                    .font(.title3)
                    .frame(width: 44, height: 44)
            }
            .accessibilityLabel(L10n.tr("fullscreen.open"))
            Button { showSettings = true } label: {
                Image(systemName: "gearshape")
                    .font(.title3)
                    .frame(width: 44, height: 44)
            }
            .accessibilityLabel(L10n.tr("settings"))
            .popover(isPresented: $showSettings) {
                SettingsPopover(mode: $mode, visual: $visual, language: $language, palette: $palette, type: $type)
                    .presentationCompactAdaptation(.popover)
                    .presentationBackground(.ultraThinMaterial)
            }
        }
        .buttonStyle(.plain)
        .padding(.leading, 20)
        .padding(.trailing, 8)
        .padding(.vertical, 4)
    }

    // MARK: Podgląd

    private var preview: some View {
        TimelineView(.everyMinute) { context in
            BoardView(snapshot: model.snapshot, date: context.date, topics: model.topics, style: style,
                      layout: model.layout, liveClock: false, offset: model.storyOffset)
        }
        .background(style.paper)
        .clipShape(.rect(cornerRadius: 22))
        .overlay {
            RoundedRectangle(cornerRadius: 22)
                .strokeBorder(style.ink.opacity(0.18), lineWidth: 1)
        }
        .accessibilityLabel(L10n.tr("preview"))
    }

    // MARK: Układ

    private var layoutSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionTitle(L10n.tr("config.layout"))
            LayoutPicker(selected: model.layout, style: style) { model.setLayout($0) }
        }
    }

    // MARK: Konfiguracja

    private var configuration: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionTitle(L10n.tr("config.topics"))
            ForEach(0..<model.layout.newsCount, id: \.self) { slot in
                let topic = TopicCatalog.shared.topic(model.allTopics[slot])
                row(number: "\(slot + 1).", title: topic?.title ?? "—",
                    subtitle: topic.flatMap { t in
                        TopicCatalog.shared.categories.first { $0.id == t.category }?.title
                    }.flatMap { $0 == topic?.title ? nil : $0 }) {
                    pickingSlot = PickerSlot(id: slot)
                }
            }
            Text(L10n.tr("config.topics.caption"))
                .font(style.type.font(size: 13))
                .opacity(0.75)
                .padding(.horizontal, 4)

            sectionTitle(L10n.tr("config.weather")).padding(.top, 10)
            row(number: nil, symbol: model.useCurrentLocation ? "location" : "building.2",
                title: model.placeDescription, subtitle: nil) {
                showLocation = true
            }

            sectionTitle(L10n.tr("config.widget")).padding(.top, 10)
            Text(L10n.tr("config.widget.howto"))
                .font(style.type.font(size: 14))
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 4)

            Button { showFullScreen = true } label: {
                Label(L10n.tr("fullscreen.open"), systemImage: "rectangle.inset.filled")
                    .font(style.type.font(size: 16, weight: .semibold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .overlay {
                        RoundedRectangle(cornerRadius: 12)
                            .strokeBorder(style.ink.opacity(0.6), lineWidth: 1)
                    }
            }
            .buttonStyle(.plain)
            .padding(.top, 6)

            footer.padding(.top, 14)
        }
    }

    private var footer: some View {
        VStack(alignment: .leading, spacing: 4) {
            if let fetched = model.snapshot.newsFetchedAt {
                Text(L10n.tr("updated", fetched.formatted(.dateTime.hour().minute().locale(L10n.locale))))
            } else if model.isRefreshing {
                Text(L10n.tr("loading"))
            } else {
                Text(L10n.tr("offline"))
            }
            Text(L10n.tr("credits.news"))
            Link(L10n.tr("credits.weather"), destination: AppLinks.openMeteo)
                .underline()
        }
        .font(style.type.font(size: 12))
        .opacity(0.7)
        .padding(.horizontal, 4)
    }

    private func sectionTitle(_ text: String) -> some View {
        Text(text.uppercased(with: L10n.locale))
            .font(style.type.font(size: 13, weight: .semibold))
            .tracking(1.2)
            .opacity(0.8)
            .padding(.horizontal, 4)
            .accessibilityAddTraits(.isHeader)
    }

    private func row(number: String?, symbol: String? = nil, title: String, subtitle: String?,
                     action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                if let number {
                    Text(number)
                        .font(style.type.font(size: 17))
                        .frame(width: 26, alignment: .leading)
                }
                if let symbol {
                    Image(systemName: symbol).frame(width: 26)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(style.type.font(size: 17, weight: .semibold))
                        .multilineTextAlignment(.leading)
                    if let subtitle {
                        Text(subtitle)
                            .font(style.type.font(size: 13))
                            .opacity(0.7)
                    }
                }
                Spacer(minLength: 8)
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .opacity(0.6)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(style.ink.opacity(0.06), in: .rect(cornerRadius: 12))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }
}

#Preview {
    ContentView()
}
