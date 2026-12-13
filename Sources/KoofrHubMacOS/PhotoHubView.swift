import SwiftUI
import AppKit

struct PhotoHubView: View {
    @EnvironmentObject var store: HubStore
    let palette: FinderPalette

    var filteredPhotos: [PhotoItem] {
        var list = store.photos
        if store.photoSubTab == .favorites {
            list = list.filter { store.photoFavorites.contains($0.favoriteKey) }
        }
        switch store.photoFilter {
        case .all: break
        case .photos: list = list.filter { !$0.isVideo }
        case .videos: list = list.filter { $0.isVideo }
        case .screenshots: list = list.filter { $0.name.lowercased().contains("screenshot") || $0.name.lowercased().contains("screen shot") }
        }
        return list
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Picker("SubTab", selection: $store.photoSubTab) {
                    ForEach(PhotoSubTab.allCases) { tab in
                        Text(tab.rawValue).tag(tab)
                    }
                }
                .pickerStyle(.segmented)
                .frame(maxWidth: 420)

                Spacer()

                Picker("Filter", selection: $store.photoFilter) {
                    ForEach(PhotoFilter.allCases) { f in
                        Text(f.rawValue).tag(f)
                    }
                }
                .frame(width: 140)

                Button {
                    store.scanPhotos()
                } label: {
                    Image(systemName: "arrow.clockwise")
                }
            }
            .padding(10)
            .background(palette.toolbarBg)

            Divider()

            switch store.photoSubTab {
            case .map:
                PhotoMapView(photos: filteredPhotos, palette: palette)
            case .albums:
                ScrollView {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 180), spacing: 14)], spacing: 14) {
                        ForEach(store.albums) { album in
                            VStack(alignment: .leading, spacing: 6) {
                                LocalThumbnailView(path: album.cover.localPath)
                                    .frame(height: 130)
                                    .clipped()
                                    .cornerRadius(8)
                                Text(album.name).font(.headline).lineLimit(1)
                                Text("\(album.count) items").font(.caption).foregroundColor(palette.textSecondary)
                            }
                            .padding(10)
                            .background(palette.sidebarBg)
                            .cornerRadius(12)
                        }
                    }
                    .padding(16)
                }
            default:
                ScrollView {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: max(2, store.config.photoGridColumns)), spacing: 8) {
                        ForEach(filteredPhotos) { photo in
                            ZStack(alignment: .topTrailing) {
                                LocalThumbnailView(path: photo.localPath)
                                    .frame(height: 150)
                                    .clipped()
                                    .cornerRadius(8)
                                    .onTapGesture { store.inspectedPhoto = photo }

                                Button {
                                    store.togglePhotoFavorite(photo)
                                } label: {
                                    Image(systemName: store.photoFavorites.contains(photo.favoriteKey) ? "heart.fill" : "heart")
                                        .foregroundColor(store.photoFavorites.contains(photo.favoriteKey) ? .red : .white)
                                        .padding(6)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                    .padding(12)
                }
            }
        }
        .sheet(item: $store.inspectedPhoto) { photo in
            PhotoExifSheet(photo: photo, palette: palette)
                .frame(minWidth: 460, minHeight: 400)
        }
    }
}

struct LocalThumbnailView: View {
    let path: String

    var body: some View {
        if let nsImage = NSImage(contentsOfFile: path) {
            Image(nsImage: nsImage)
                .resizable()
                .scaledToFill()
        } else {
            ZStack {
                Color.gray.opacity(0.2)
                Image(systemName: "photo")
                    .foregroundColor(.secondary)
            }
        }
    }
}

private struct PhotoExifSheet: View {
    @Environment(\.dismiss) var dismiss
    let photo: PhotoItem
    let palette: FinderPalette

    var body: some View {
        let info = MediaRepository.shared.inspectExif(for: photo)
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text(info.fileName).font(.title3.bold())
                Spacer()
                Button("Close") { dismiss() }
            }
            Divider()
            LocalThumbnailView(path: photo.localPath)
                .frame(height: 180)
                .cornerRadius(10)
            Group {
                LabeledContent("Dimensions", value: info.dimensions)
                LabeledContent("Size", value: info.sizeText)
                LabeledContent("Date Taken", value: info.dateTaken)
                LabeledContent("Camera", value: info.camera)
                LabeledContent("Lens / Exposure", value: info.lensSettings)
                if let lat = info.latitude, let lon = info.longitude {
                    LabeledContent("GPS", value: String(format: "%.5f, %.5f", lat, lon))
                }
            }
            Spacer()
            HStack {
                Button("Open in Preview") {
                    ActionRouter.shared.openWithDefaultApp(localPath: photo.localPath)
                }
                Button("Reveal in Finder") {
                    ActionRouter.shared.revealInFinder(localPath: photo.localPath)
                }
            }
        }
        .padding(20)
    }
}
