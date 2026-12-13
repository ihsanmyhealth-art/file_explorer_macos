import SwiftUI
import MapKit

struct PhotoMapView: View {
    @EnvironmentObject var store: HubStore
    let photos: [PhotoItem]
    let palette: FinderPalette

    @State private var cameraPosition: MapCameraPosition = .automatic

    var geotagged: [PhotoItem] {
        photos.filter { $0.hasGps }
    }

    var body: some View {
        ZStack(alignment: .topTrailing) {
            Map(position: $cameraPosition) {
                ForEach(geotagged) { item in
                    if let coord = item.coordinate {
                        Annotation(item.name, coordinate: coord) {
                            Button {
                                store.inspectedPhoto = item
                            } label: {
                                VStack(spacing: 2) {
                                    Image(systemName: "camera.circle.fill")
                                        .font(.title)
                                        .foregroundColor(palette.accent)
                                        .background(Circle().fill(.white))
                                    Text(item.name)
                                        .font(.caption2)
                                        .padding(.horizontal, 4)
                                        .background(.ultraThinMaterial)
                                        .cornerRadius(4)
                                }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            .mapStyle(selectedMapStyle)

            Picker("Map Layer", selection: Binding(
                get: { store.config.mapLayerStyle },
                set: { style in store.updateConfig { $0.mapLayerStyle = style } }
            )) {
                ForEach(MapLayerStyle.allCases) { style in
                    Text(style.rawValue).tag(style)
                }
            }
            .pickerStyle(.segmented)
            .frame(width: 240)
            .padding(12)
            .background(.ultraThinMaterial)
            .cornerRadius(10)
            .padding(14)
        }
    }

    private var selectedMapStyle: MapStyle {
        switch store.config.mapLayerStyle {
        case .street: return .standard
        case .satellite: return .imagery
        case .hybrid: return .hybrid
        }
    }
}
