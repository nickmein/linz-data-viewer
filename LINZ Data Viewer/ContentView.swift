import CoreLocation
import SwiftUI

#if os(macOS)
import AppKit
#else
import UIKit
#endif

struct ContentView: View {
    private static let defaultAPIKey = "813d89e0dcbf4ff0842198018db8f702"

    @AppStorage("linzAPIKey") private var apiKey = ContentView.defaultAPIKey
    @AppStorage("linzTileSource") private var tileSourceRawValue = LINZTileSource.christchurchUrban2025.rawValue
    @AppStorage("linzCustomLayerID") private var customLayerID = ""

    @State private var locationService = LocationService()
    @State private var mapController = AerialMapController()
    @State private var hasCenteredOnFirstFix = false
    @State private var showSettings = false
    @State private var copiedFeedback = false

    private var tileSource: LINZTileSource {
        LINZTileSource(rawValue: tileSourceRawValue) ?? .christchurchUrban2025
    }

    var body: some View {
        ZStack {
            AerialMapView(
                controller: mapController,
                apiKey: apiKey,
                tileSource: tileSource,
                customLayerID: customLayerID
            )
            .ignoresSafeArea()

            VStack {
                HStack {
                    Spacer()
                    mapControls
                }

                Spacer()

                HStack(alignment: .bottom, spacing: 12) {
                    positionCard
                    Spacer(minLength: 8)
                    attributionBadge
                }
            }
            .padding()
        }
        .task {
            locationService.start()
        }
        .onChange(of: locationService.currentLocation) { _, newLocation in
            guard let newLocation, !hasCenteredOnFirstFix else { return }
            hasCenteredOnFirstFix = true
            mapController.center(on: newLocation.coordinate)
        }
        .sheet(isPresented: $showSettings) {
            SettingsSheet(
                apiKey: $apiKey,
                tileSourceRawValue: $tileSourceRawValue,
                customLayerID: $customLayerID,
                defaultAPIKey: Self.defaultAPIKey
            )
        }
    }

    private var mapControls: some View {
        VStack(spacing: 8) {
            VStack(spacing: 0) {
                Button {
                    mapController.zoomIn()
                } label: {
                    Image(systemName: "plus")
                        .frame(width: 36, height: 36)
                        .contentShape(Rectangle())
                }
                .keyboardShortcut("=", modifiers: [])
                .help("Zoom In")

                Divider()
                    .frame(width: 24)

                Button {
                    mapController.zoomOut()
                } label: {
                    Image(systemName: "minus")
                        .frame(width: 36, height: 36)
                        .contentShape(Rectangle())
                }
                .keyboardShortcut("-", modifiers: [])
                .help("Zoom Out")
            }
            .buttonStyle(.plain)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(.separator.opacity(0.4))
            )

            Button {
                if let coordinate = locationService.currentLocation?.coordinate {
                    mapController.center(on: coordinate)
                }
            } label: {
                Image(systemName: locationService.currentLocation == nil ? "location" : "location.fill")
                    .frame(width: 36, height: 36)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(locationService.currentLocation == nil)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(.separator.opacity(0.4))
            )
            .help("Center on Current Location")

            Button {
                showSettings = true
            } label: {
                Image(systemName: "key")
                    .frame(width: 36, height: 36)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(.separator.opacity(0.4))
            )
            .help("LINZ Layer & API Key Settings")
        }
    }

    private var positionCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Circle()
                    .fill(statusColor)
                    .frame(width: 8, height: 8)

                Text("NZTM2000 (EPSG:2193)")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)

                Spacer(minLength: 8)

                if let nztm = locationService.nztmCoordinate {
                    Button {
                        copyToClipboard(nztm.copyableString)
                    } label: {
                        Label(
                            copiedFeedback ? "Copied" : "Copy",
                            systemImage: copiedFeedback ? "checkmark" : "doc.on.doc"
                        )
                        .font(.caption)
                    }
                    .buttonStyle(.borderless)
                }
            }

            if let nztm = locationService.nztmCoordinate, let location = locationService.currentLocation {
                HStack(spacing: 16) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Easting")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                        Text(nztm.formattedEasting)
                            .font(.title3.monospacedDigit().weight(.semibold))
                    }

                    VStack(alignment: .leading, spacing: 2) {
                        Text("Northing")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                        Text(nztm.formattedNorthing)
                            .font(.title3.monospacedDigit().weight(.semibold))
                    }
                }

                Text(coordinateDetails(for: location))
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(.secondary)
            } else {
                HStack(spacing: 8) {
                    Text(statusMessage)
                        .font(.subheadline)
                        .foregroundStyle(.primary)

                    if locationService.status == .denied {
                        Button("Settings") {
                            openLocationSettings()
                        }
                        .font(.caption)
                        .buttonStyle(.bordered)
                    }
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .frame(maxWidth: 340, alignment: .leading)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(.separator.opacity(0.4))
        )
    }

    private var attributionBadge: some View {
        Text("Imagery: Toitū Te Whenua LINZ (CC BY 4.0)")
            .font(.caption2)
            .foregroundStyle(.secondary)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(.regularMaterial, in: Capsule())
    }

    private var statusColor: Color {
        switch locationService.status {
        case .active:
            return .green
        case .idle, .requestingPermission, .searching:
            return .orange
        case .unavailable, .denied, .error:
            return .red
        }
    }

    private var statusMessage: String {
        switch locationService.status {
        case .idle, .requestingPermission:
            return "Requesting location permission…"
        case .searching:
            return "Waiting for GPS fix…"
        case .active:
            return "Location active"
        case .unavailable:
            return "GPS location currently unavailable"
        case .denied:
            return "Location permission denied"
        case .error(let message):
            return "Location error: \(message)"
        }
    }

    private func coordinateDetails(for location: CLLocation) -> String {
        let lat = String(format: "%.5f°", location.coordinate.latitude)
        let lon = String(format: "%.5f°", location.coordinate.longitude)
        if location.horizontalAccuracy >= 0 {
            let accuracy = Int(location.horizontalAccuracy.rounded())
            return "±\(accuracy) m  •  \(lat), \(lon)"
        }
        return "\(lat), \(lon)"
    }

    private func copyToClipboard(_ text: String) {
        #if os(macOS)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        #else
        UIPasteboard.general.string = text
        #endif

        copiedFeedback = true
        Task {
            try? await Task.sleep(for: .seconds(1.5))
            copiedFeedback = false
        }
    }

    private func openLocationSettings() {
        #if os(macOS)
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_LocationServices") {
            NSWorkspace.shared.open(url)
        }
        #else
        if let url = URL(string: UIApplication.openSettingsURLString) {
            UIApplication.shared.open(url)
        }
        #endif
    }
}

private struct SettingsSheet: View {
    @Binding var apiKey: String
    @Binding var tileSourceRawValue: String
    @Binding var customLayerID: String
    let defaultAPIKey: String
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Layer", selection: $tileSourceRawValue) {
                        ForEach(LINZTileSource.allCases) { source in
                            Text(source.displayName).tag(source.rawValue)
                        }
                    }

                    if tileSourceRawValue == LINZTileSource.customLayer.rawValue {
                        TextField("Layer ID (e.g. 123118)", text: $customLayerID)
                            .autocorrectionDisabled()
                    }
                } header: {
                    Text("LINZ Imagery Source")
                } footer: {
                    Text("data.linz.govt.nz layers (e.g. 123118, 122717, 50767) use your LINZ Data Service API key. LINZ Basemaps requires a separate basemaps.linz.govt.nz key.")
                }

                Section {
                    TextField("API Key", text: $apiKey)
                        .autocorrectionDisabled()
                } header: {
                    Text("API Key")
                }

                Section {
                    Button("Restore Default Key") {
                        apiKey = defaultAPIKey
                    }
                }
            }
            .navigationTitle("Settings")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        dismiss()
                    }
                }
            }
        }
        .frame(minWidth: 420, minHeight: 280)
    }
}

#Preview {
    ContentView()
}
