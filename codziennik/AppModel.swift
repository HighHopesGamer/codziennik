import CoreLocation
import Observation
import SwiftUI

/// Stan aplikacji: wybrane tematy, miejsce pogody, ostatnie dane tablicy.
@Observable
final class AppModel {
    var snapshot: BoardSnapshot = SnapshotStore.load()
    var topics: [String] = BoardSettings.topics
    var useCurrentLocation: Bool = BoardSettings.useCurrentLocation
    var manualPlace: WeatherPlace? = BoardSettings.manualPlace
    var isRefreshing = false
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
        var list = topics
        if let existing = list.firstIndex(of: id) { list.swapAt(existing, slot) } else { list[slot] = id }
        topics = BoardSettings.normalized(list)
        BoardSettings.topics = topics
        settingsChanged()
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
    }
}
