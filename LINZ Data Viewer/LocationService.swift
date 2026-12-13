import CoreLocation
import Foundation
import Observation

/// Tracks the device's GPS/CoreLocation position and converts fixes into NZTM2000 coordinates.
@Observable
@MainActor
final class LocationService {
    enum Status: Equatable {
        case idle
        case requestingPermission
        case searching
        case active
        case unavailable
        case denied
        case error(String)
    }

    private(set) var currentLocation: CLLocation?
    private(set) var nztmCoordinate: NZTMCoordinate?
    private(set) var status: Status = .idle

    private let manager = CLLocationManager()
    private let delegateProxy: DelegateProxy
    private var updatesTask: Task<Void, Never>?

    init() {
        let proxy = DelegateProxy()
        self.delegateProxy = proxy
        manager.delegate = proxy
        manager.desiredAccuracy = kCLLocationAccuracyBest

        proxy.onAuthorizationChange = { [weak self] authStatus in
            self?.handleAuthorizationChange(authStatus)
        }
    }

    /// Starts requesting authorization (if needed) and streaming live location updates.
    func start() {
        guard updatesTask == nil else { return }

        let authStatus = manager.authorizationStatus
        switch authStatus {
        case .notDetermined:
            status = .requestingPermission
            manager.requestWhenInUseAuthorization()
        case .restricted, .denied:
            status = .denied
        case .authorizedAlways, .authorizedWhenInUse:
            beginLiveUpdates()
        @unknown default:
            beginLiveUpdates()
        }
    }

    /// Stops streaming location updates.
    func stop() {
        updatesTask?.cancel()
        updatesTask = nil
    }

    private func handleAuthorizationChange(_ authStatus: CLAuthorizationStatus) {
        switch authStatus {
        case .authorizedAlways, .authorizedWhenInUse:
            beginLiveUpdates()
        case .denied, .restricted:
            stop()
            status = .denied
        case .notDetermined:
            status = .requestingPermission
        @unknown default:
            break
        }
    }

    private func beginLiveUpdates() {
        guard updatesTask == nil else { return }
        status = currentLocation == nil ? .searching : .active

        updatesTask = Task { [weak self] in
            guard let self else { return }
            do {
                let updates = CLLocationUpdate.liveUpdates()
                for try await update in updates {
                    if Task.isCancelled { break }

                    if update.authorizationDenied || update.authorizationDeniedGlobally {
                        self.status = .denied
                        continue
                    }

                    if let location = update.location {
                        self.currentLocation = location
                        self.nztmCoordinate = NZTMConverter.fromGeographic(
                            latitude: location.coordinate.latitude,
                            longitude: location.coordinate.longitude
                        )
                        self.status = .active
                    } else if update.locationUnavailable {
                        if self.currentLocation == nil {
                            self.status = .unavailable
                        }
                    }
                }
            } catch is CancellationError {
                // Normal cancellation when stopping updates.
            } catch {
                self.status = .error(error.localizedDescription)
            }
            self.updatesTask = nil
        }
    }
}

private final class DelegateProxy: NSObject, CLLocationManagerDelegate {
    var onAuthorizationChange: (@MainActor (CLAuthorizationStatus) -> Void)?

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status = manager.authorizationStatus
        Task { @MainActor [weak self] in
            self?.onAuthorizationChange?(status)
        }
    }
}
