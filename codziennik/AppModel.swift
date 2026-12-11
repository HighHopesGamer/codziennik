import CoreLocation
import Observation
import SwiftUI

/// Stan aplikacji: wybrane tematy, miejsce pogody, ostatnie dane tablicy.
@Observable
final class AppModel {
    var snapshot: BoardSnapshot = SnapshotStore.load()
    /// Wszystkie 5 zapamiętanych tematów; układ pokazuje pierwsze `layout.newsCount`.
    var allTopics: [String] = BoardSettings.allTopics
    var layout: BoardLayout = BoardLayout.current
    var topics: [String] { Array(allTopics.prefix(layout.newsCount)) }
    var useCurrentLocation: Bool = BoardSettings.useCurrentLocation
    var manualPlace: WeatherPlace? = BoardSettings.manualPlace
    var isRefreshing = false
    var storyOffset: Int = BoardSettings.storyOffset
    var needsOnboarding: Bool = !BoardSettings.onboarded
    var locationStatus: CLAuthorizationStatus = .notDetermined

    @ObservationIgnored let location = LocationProvider()

    init() {
        locationStatus = location.authorization
        location.onAuthorizationChange = { [weak self] in
            Task { @MainActor in
                guard let self else { return }
                let changed = self.locationStatus != self.location.authorization
                self.locationStatus = self.location.authorization
                if changed { await self.refresh(force: true) }
            }
        }
    }

    var placeDescription: String {
        if !useCurrentLocation, let manualPlace { return manualPlace.name }
        if locationStatus == .denied || locationStatus == .restricted { return L10n.tr("location.denied.short") }
        let name = snapshot.weather?.placeName ?? BoardSettings.lastLocation?.name ?? ""
        return name.isEmpty ? L10n.tr("location.current") : L10n.tr("location.currentNamed", name)
    }

    func setTopic(_ id: String, at slot: Int) {
        var list = allTopics
        if let existing = list.firstIndex(of: id) { list.swapAt(existing, slot) } else { list[slot] = id }
        allTopics = BoardSettings.normalized(list, count: BoardSettings.maxSlots)
        BoardSettings.allTopics = allTopics
        settingsChanged()
    }

    func setLayout(_ new: BoardLayout) {
        guard new != layout else { return }
        layout = new
        BoardLayout.current = new
        SnapshotStore.reloadWidgets()
        settingsChanged()
    }

    /// Pierwsze uruchomienie: użytkownik wybrał trzy tematy.
    func finishOnboarding(with ids: [String]) {
        allTopics = BoardSettings.normalized(ids + allTopics, count: BoardSettings.maxSlots)
        BoardSettings.allTopics = allTopics
        BoardSettings.onboarded = true
        needsOnboarding = false
        settingsChanged()
    }

    /// Przycisk ↻: w każdym temacie następna wiadomość z puli, plus świeże dane z serwera.
    func showOtherStories() {
        storyOffset += 1
        BoardSettings.storyOffset = storyOffset
        SnapshotStore.reloadWidgets()
        Task { await refresh(force: true) }
    }

    func useCurrent() {
        useCurrentLocation = true
        BoardSettings.useCurrentLocation = true
        if locationStatus == .notDetermined { location.requestPermission() }
        settingsChanged()
    }

    func useManual(_ place: WeatherPlace) {
        manualPlace = place
        useCurrentLocation = false
        BoardSettings.manualPlace = place
        BoardSettings.useCurrentLocation = false
        settingsChanged()
    }

    func requestLocationIfNeeded() {
        if useCurrentLocation && locationStatus == .notDetermined { location.requestPermission() }
    }

    private func settingsChanged() {
        Task { await refresh(force: true) }
    }

    func refresh(force: Bool = false) async {
        isRefreshing = true
        snapshot = await SnapshotStore.refresh(force: force, location: location)
        isRefreshing = false
        SnapshotStore.reloadWidgets()
        await TopicCatalog.checkForUpdate()
    }
}
