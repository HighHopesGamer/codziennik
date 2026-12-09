import CoreLocation
import MapKit

/// Jednorazowe pobranie bieżącej lokalizacji (aplikacja i widget) z limitem czasu.
nonisolated final class LocationProvider: NSObject, CLLocationManagerDelegate, @unchecked Sendable {
    private let manager = CLLocationManager()
    private var continuation: CheckedContinuation<CLLocation?, Never>?
    private let lock = NSLock()
    /// Wywoływane po zmianie zgody na lokalizację (aplikacja odświeża wtedy pogodę).
    var onAuthorizationChange: (@Sendable () -> Void)?

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyKilometer
    }

    var authorization: CLAuthorizationStatus { manager.authorizationStatus }

    var isAuthorized: Bool {
        authorization == .authorizedWhenInUse || authorization == .authorizedAlways
    }

    func requestPermission() {
        manager.requestWhenInUseAuthorization()
    }

    /// Lokalizacja lub nil (brak zgody, błąd, przekroczony czas).
    func currentLocation(timeout: TimeInterval = 8) async -> CLLocation? {
        #if WIDGET_EXTENSION
        guard manager.isAuthorizedForWidgetUpdates else { return nil }
        #else
        guard isAuthorized else { return nil }
        #endif
        if let recent = manager.location, recent.timestamp.timeIntervalSinceNow > -900 {
            return recent
        }
        return await withCheckedContinuation { cont in
            lock.withLock { continuation = cont }
            manager.requestLocation()
            DispatchQueue.main.asyncAfter(deadline: .now() + timeout) { [weak self] in
                self?.finish(nil)
            }
        }
    }

    private func finish(_ location: CLLocation?) {
        let cont: CheckedContinuation<CLLocation?, Never>? = lock.withLock {
            let c = continuation
            continuation = nil
            return c
        }
        cont?.resume(returning: location)
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        finish(locations.last)
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        onAuthorizationChange?()
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        finish(nil)
    }

    /// Nazwa miejscowości dla współrzędnych (MapKit, w języku aplikacji).
    static func placeName(for location: CLLocation) async -> String? {
        guard let request = MKReverseGeocodingRequest(location: location) else { return nil }
        request.preferredLocale = L10n.locale
        guard let item = try? await request.mapItems.first else { return nil }
        return item.addressRepresentations?.cityName ?? item.name
    }
}
