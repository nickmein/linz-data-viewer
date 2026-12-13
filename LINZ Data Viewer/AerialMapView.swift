import MapKit
import Observation
import SwiftUI

/// Supported LINZ tile sources.
enum LINZTileSource: String, CaseIterable, Identifiable {
    case christchurchUrban2025 = "123118"
    case canterburyRural2025 = "122717"
    case nzTopo50 = "50767"
    case customLayer = "custom"
    case basemapsAerial = "basemaps"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .christchurchUrban2025:
            return "Christchurch 0.075m Urban Aerial (2025)"
        case .canterburyRural2025:
            return "Canterbury 0.25m Rural Aerial (2025)"
        case .nzTopo50:
            return "NZ Topo50 Maps"
        case .customLayer:
            return "Custom data.linz.govt.nz Layer ID"
        case .basemapsAerial:
            return "LINZ Basemaps Nationwide Aerial"
        }
    }

    var isRegionalOverlay: Bool {
        self != .basemapsAerial
    }
}

/// Controls camera actions (zoom and centering) on the underlying `MKMapView`.
@Observable
@MainActor
final class AerialMapController {
    fileprivate weak var mapView: MKMapView?
    fileprivate var currentOverlaySignature: String = ""
    fileprivate var currentOverlay: MKTileOverlay?

    func zoomIn() {
        guard let mapView else { return }
        guard let camera = mapView.camera.copy() as? MKMapCamera else { return }
        camera.centerCoordinateDistance = max(camera.centerCoordinateDistance * 0.5, 80)
        mapView.setCamera(camera, animated: true)
    }

    func zoomOut() {
        guard let mapView else { return }
        guard let camera = mapView.camera.copy() as? MKMapCamera else { return }
        camera.centerCoordinateDistance = min(camera.centerCoordinateDistance * 2.0, 15_000_000)
        mapView.setCamera(camera, animated: true)
    }

    func center(on coordinate: CLLocationCoordinate2D, distanceMeters: CLLocationDistance = 1_500) {
        guard let mapView else { return }
        let camera = MKMapCamera(
            lookingAtCenter: coordinate,
            fromDistance: distanceMeters,
            pitch: 0,
            heading: mapView.camera.heading
        )
        mapView.setCamera(camera, animated: true)
    }
}

/// Cross-platform MapKit view displaying LINZ aerial photography tiles with pan and zoom support.
struct AerialMapView: View {
    let controller: AerialMapController
    let apiKey: String
    let tileSource: LINZTileSource
    let customLayerID: String

    var body: some View {
        PlatformAerialMap(
            controller: controller,
            apiKey: apiKey,
            tileSource: tileSource,
            customLayerID: customLayerID
        )
    }
}

private enum LINZTileConfig {
    /// Default region centered over New Zealand until a GPS fix is available.
    static let defaultRegion = MKCoordinateRegion(
        center: CLLocationCoordinate2D(latitude: -41.5, longitude: 173.0),
        span: MKCoordinateSpan(latitudeDelta: 12.0, longitudeDelta: 10.0)
    )

    static func makeOverlay(
        apiKey: String,
        source: LINZTileSource,
        customLayerID: String
    ) -> MKTileOverlay? {
        let trimmedKey = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedKey.isEmpty else { return nil }

        let template: String
        switch source {
        case .christchurchUrban2025, .canterburyRural2025, .nzTopo50:
            template = "https://tiles-cdn.koordinates.com/services;key=\(trimmedKey)/tiles/v4/layer=\(source.rawValue),style=auto/EPSG:3857/{z}/{x}/{y}.png"
        case .customLayer:
            let trimmedLayer = customLayerID.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmedLayer.isEmpty else { return nil }
            template = "https://tiles-cdn.koordinates.com/services;key=\(trimmedKey)/tiles/v4/layer=\(trimmedLayer),style=auto/EPSG:3857/{z}/{x}/{y}.png"
        case .basemapsAerial:
            template = "https://basemaps.linz.govt.nz/v1/tiles/aerial/WebMercatorQuad/{z}/{x}/{y}.png?api=\(trimmedKey)"
        }

        let overlay = MKTileOverlay(urlTemplate: template)
        // Regional layers leave Apple's base map underneath outside their coverage bounds.
        overlay.canReplaceMapContent = !source.isRegionalOverlay
        overlay.minimumZ = 0
        overlay.maximumZ = 21
        return overlay
    }
}

private final class MapCoordinator: NSObject, MKMapViewDelegate {
    nonisolated func mapView(_ mapView: MKMapView, rendererFor overlay: any MKOverlay) -> MKOverlayRenderer {
        if let tileOverlay = overlay as? MKTileOverlay {
            return MKTileOverlayRenderer(tileOverlay: tileOverlay)
        }
        return MKOverlayRenderer(overlay: overlay)
    }
}

@MainActor
private func configureMapView(
    _ mapView: MKMapView,
    coordinator: MapCoordinator,
    controller: AerialMapController,
    apiKey: String,
    tileSource: LINZTileSource,
    customLayerID: String
) {
    mapView.delegate = coordinator
    mapView.showsUserLocation = true
    mapView.isZoomEnabled = true
    mapView.isScrollEnabled = true
    mapView.isRotateEnabled = true
    mapView.isPitchEnabled = false
    mapView.setRegion(LINZTileConfig.defaultRegion, animated: false)

    #if os(macOS)
    mapView.showsCompass = true
    mapView.showsScale = true
    #endif

    controller.mapView = mapView
    updateTileOverlay(
        on: mapView,
        controller: controller,
        apiKey: apiKey,
        tileSource: tileSource,
        customLayerID: customLayerID
    )
}

@MainActor
private func updateTileOverlay(
    on mapView: MKMapView,
    controller: AerialMapController,
    apiKey: String,
    tileSource: LINZTileSource,
    customLayerID: String
) {
    controller.mapView = mapView
    let signature = "\(apiKey)|\(tileSource.rawValue)|\(customLayerID)"
    guard controller.currentOverlaySignature != signature else { return }
    controller.currentOverlaySignature = signature

    if let existing = controller.currentOverlay {
        mapView.removeOverlay(existing)
        controller.currentOverlay = nil
    }

    if let overlay = LINZTileConfig.makeOverlay(
        apiKey: apiKey,
        source: tileSource,
        customLayerID: customLayerID
    ) {
        mapView.addOverlay(overlay, level: .aboveLabels)
        controller.currentOverlay = overlay
    }
}

#if os(macOS)
private struct PlatformAerialMap: NSViewRepresentable {
    let controller: AerialMapController
    let apiKey: String
    let tileSource: LINZTileSource
    let customLayerID: String

    func makeCoordinator() -> MapCoordinator {
        MapCoordinator()
    }

    func makeNSView(context: Context) -> MKMapView {
        let mapView = MKMapView(frame: .zero)
        configureMapView(
            mapView,
            coordinator: context.coordinator,
            controller: controller,
            apiKey: apiKey,
            tileSource: tileSource,
            customLayerID: customLayerID
        )
        return mapView
    }

    func updateNSView(_ nsView: MKMapView, context: Context) {
        updateTileOverlay(
            on: nsView,
            controller: controller,
            apiKey: apiKey,
            tileSource: tileSource,
            customLayerID: customLayerID
        )
    }
}
#else
private struct PlatformAerialMap: UIViewRepresentable {
    let controller: AerialMapController
    let apiKey: String
    let tileSource: LINZTileSource
    let customLayerID: String

    func makeCoordinator() -> MapCoordinator {
        MapCoordinator()
    }

    func makeUIView(context: Context) -> MKMapView {
        let mapView = MKMapView(frame: .zero)
        configureMapView(
            mapView,
            coordinator: context.coordinator,
            controller: controller,
            apiKey: apiKey,
            tileSource: tileSource,
            customLayerID: customLayerID
        )
        return mapView
    }

    func updateUIView(_ uiView: MKMapView, context: Context) {
        updateTileOverlay(
            on: uiView,
            controller: controller,
            apiKey: apiKey,
            tileSource: tileSource,
            customLayerID: customLayerID
        )
    }
}
#endif
