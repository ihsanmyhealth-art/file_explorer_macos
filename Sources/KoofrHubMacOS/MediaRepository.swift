import Foundation
import ImageIO
import CoreLocation
import AppKit

final class MediaRepository {
    static let shared = MediaRepository()
    private let fm = FileManager.default

    private init() {}

    func scanLocalPhotos() -> [PhotoItem] {
        let roots = [
            fm.urls(for: .picturesDirectory, in: .userDomainMask).first,
            fm.urls(for: .downloadsDirectory, in: .userDomainMask).first,
            fm.urls(for: .desktopDirectory, in: .userDomainMask).first
        ].compactMap { $0 }

        var items: [PhotoItem] = []
        let imageExts: Set<String> = ["jpg", "jpeg", "png", "heic", "heif", "webp", "gif", "dng", "tiff"]
        let videoExts: Set<String> = ["mp4", "mov", "m4v", "mkv", "avi"]

        for root in roots {
            guard let enumerator = fm.enumerator(
                at: root,
                includingPropertiesForKeys: [.isDirectoryKey, .fileSizeKey, .contentModificationDateKey],
                options: [.skipsHiddenFiles]
            ) else { continue }

            for case let url as URL in enumerator {
                if items.count >= 600 { break }
                let vals = try? url.resourceValues(forKeys: [.isDirectoryKey, .fileSizeKey, .contentModificationDateKey])
                if vals?.isDirectory == true { continue }
                let ext = url.pathExtension.lowercased()
                let isImg = imageExts.contains(ext)
                let isVid = videoExts.contains(ext)
                guard isImg || isVid else { continue }

                let meta = extractImageMetadata(from: url)
                let modMs = Int64((vals?.contentModificationDate?.timeIntervalSince1970 ?? 0) * 1000)
                let bucket = url.deletingLastPathComponent().lastPathComponent
                items.append(PhotoItem(
                    id: url.path,
                    localPath: url.path,
                    name: url.lastPathComponent,
                    bucketName: bucket.isEmpty ? "Photos" : bucket,
                    dateTakenMs: meta.dateTakenMs > 0 ? meta.dateTakenMs : modMs,
                    dateCreatedSource: meta.dateTakenMs > 0 ? "EXIF" : "Date Modified",
                    sizeBytes: Int64(vals?.fileSize ?? 0),
                    width: meta.width,
                    height: meta.height,
                    mimeType: isVid ? "video/mp4" : "image/jpeg",
                    isVideo: isVid,
                    isRemote: false,
                    latitude: meta.latitude,
                    longitude: meta.longitude,
                    cameraModel: meta.cameraModel
                ))
            }
        }
        return items.sorted { $0.dateTakenMs > $1.dateTakenMs }
    }

    func buildAlbums(from photos: [PhotoItem]) -> [PhotoAlbum] {
        let grouped = Dictionary(grouping: photos, by: { $0.bucketName })
        return grouped.compactMap { (name, group) in
            guard let cover = group.first else { return nil }
            return PhotoAlbum(name: name, cover: cover, count: group.count, items: group)
        }.sorted { $0.count > $1.count }
    }

    func inspectExif(for item: PhotoItem) -> PhotoExifInfo {
        let url = URL(fileURLWithPath: item.localPath)
        let meta = extractImageMetadata(from: url)
        return PhotoExifInfo(
            fileName: item.name,
            dimensions: "\(max(item.width, meta.width)) × \(max(item.height, meta.height))",
            sizeText: Formatters.bytes(item.sizeBytes),
            dateTaken: Formatters.date(item.dateTakenMs),
            camera: meta.cameraModel.isEmpty ? "Unknown Camera" : meta.cameraModel,
            lensSettings: meta.lensSettings.isEmpty ? "—" : meta.lensSettings,
            path: item.localPath,
            latitude: meta.latitude ?? item.latitude,
            longitude: meta.longitude ?? item.longitude
        )
    }

    private struct RawImageMeta {
        var width: Int = 0
        var height: Int = 0
        var latitude: Double? = nil
        var longitude: Double? = nil
        var cameraModel: String = ""
        var lensSettings: String = ""
        var dateTakenMs: Int64 = 0
    }

    private func extractImageMetadata(from url: URL) -> RawImageMeta {
        var out = RawImageMeta()
        guard let src = CGImageSourceCreateWithURL(url as CFURL, nil),
              let props = CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [CFString: Any] else {
            return out
        }

        out.width = props[kCGImagePropertyPixelWidth] as? Int ?? 0
        out.height = props[kCGImagePropertyPixelHeight] as? Int ?? 0

        if let tiff = props[kCGImagePropertyTIFFDictionary] as? [CFString: Any] {
            let make = tiff[kCGImagePropertyTIFFMake] as? String ?? ""
            let model = tiff[kCGImagePropertyTIFFModel] as? String ?? ""
            out.cameraModel = [make, model].filter { !$0.isEmpty }.joined(separator: " ")
        }

        if let exif = props[kCGImagePropertyExifDictionary] as? [CFString: Any] {
            let fNumber = exif[kCGImagePropertyExifFNumber] as? Double
            let iso = (exif[kCGImagePropertyExifISOSpeedRatings] as? [Int])?.first
            let focal = exif[kCGImagePropertyExifFocalLength] as? Double
            var parts: [String] = []
            if let f = focal { parts.append(String(format: "%.0fmm", f)) }
            if let fn = fNumber { parts.append(String(format: "f/%.1f", fn)) }
            if let i = iso { parts.append("ISO \(i)") }
            out.lensSettings = parts.joined(separator: " · ")

            if let dateStr = exif[kCGImagePropertyExifDateTimeOriginal] as? String {
                let fmt = DateFormatter()
                fmt.dateFormat = "yyyy:MM:dd HH:mm:ss"
                if let parsed = fmt.date(from: dateStr) {
                    out.dateTakenMs = Int64(parsed.timeIntervalSince1970 * 1000)
                }
            }
        }

        if let gps = props[kCGImagePropertyGPSDictionary] as? [CFString: Any],
           var lat = gps[kCGImagePropertyGPSLatitude] as? Double,
           var lon = gps[kCGImagePropertyGPSLongitude] as? Double {
            if let latRef = gps[kCGImagePropertyGPSLatitudeRef] as? String, latRef == "S" { lat = -abs(lat) }
            if let lonRef = gps[kCGImagePropertyGPSLongitudeRef] as? String, lonRef == "W" { lon = -abs(lon) }
            out.latitude = lat
            out.longitude = lon
        }

        return out
    }
}
