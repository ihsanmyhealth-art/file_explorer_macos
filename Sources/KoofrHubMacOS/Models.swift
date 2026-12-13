import Foundation
import CoreLocation

enum StorageSource: String, Codable, CaseIterable, Hashable {
    case local = "LOCAL"
    case remote = "REMOTE"
    case category = "CATEGORY"
}

enum CloudAccountType: String, Codable, CaseIterable, Identifiable, Hashable {
    case koofr = "KOOFR"
    case webdav = "WEBDAV"
    case googleDrive = "GOOGLE_DRIVE"
    case oneDrive = "ONEDRIVE"
    case ftp = "FTP"
    case ftps = "FTPS"
    case sftp = "SFTP"

    var id: String { rawValue }

    var label: String {
        switch self {
        case .koofr: return "Koofr"
        case .webdav: return "WebDAV"
        case .googleDrive: return "Google Drive"
        case .oneDrive: return "OneDrive"
        case .ftp: return "FTP"
        case .ftps: return "FTPS (TLS)"
        case .sftp: return "SFTP (SSH)"
        }
    }

    var defaultPort: Int {
        switch self {
        case .koofr, .webdav, .googleDrive, .oneDrive: return 443
        case .ftp, .ftps: return 21
        case .sftp: return 22
        }
    }
}

enum CloudKind: String, Codable, Hashable {
    case koofr = "KOOFR"
    case gdrive = "GDRIVE"
    case onedrive = "ONEDRIVE"
    case dropbox = "DROPBOX"
    case other = "OTHER"
}

enum LibraryCategory: String, Codable, CaseIterable, Identifiable, Hashable {
    case images = "IMAGES"
    case videos = "VIDEOS"
    case audio = "AUDIO"
    case documents = "DOCUMENTS"
    case archives = "ARCHIVES"
    case recent = "RECENT"

    var id: String { rawValue }

    var label: String {
        switch self {
        case .images: return "Images"
        case .videos: return "Videos"
        case .audio: return "Audio"
        case .documents: return "Documents"
        case .archives: return "Archives"
        case .recent: return "Recent"
        }
    }

    var symbolName: String {
        switch self {
        case .images: return "photo"
        case .videos: return "film"
        case .audio: return "waveform"
        case .documents: return "doc.text"
        case .archives: return "archivebox"
        case .recent: return "clock"
        }
    }
}

enum HubSection: String, CaseIterable, Identifiable, Hashable {
    case home = "Home"
    case files = "Files"
    case photos = "Photos"
    case pinned = "Pinned"
    case tools = "Tools"

    var id: String { rawValue }

    var symbolName: String {
        switch self {
        case .home: return "house"
        case .files: return "folder"
        case .photos: return "photo.on.rectangle.angled"
        case .pinned: return "pin"
        case .tools: return "wrench.and.screwdriver"
        }
    }
}

enum PhotoSubTab: String, CaseIterable, Identifiable, Hashable {
    case timeline = "Timeline"
    case albums = "Albums"
    case map = "Map"
    case favorites = "Favorites"
    case cloud = "Cloud"

    var id: String { rawValue }
}

enum SearchScope: String, CaseIterable, Identifiable, Hashable {
    case folder = "This Folder"
    case device = "All Mac"
    case cloud = "Cloud"

    var id: String { rawValue }
}

enum MapLayerStyle: String, Codable, CaseIterable, Identifiable, Hashable {
    case street = "Street"
    case satellite = "Satellite"
    case hybrid = "Hybrid"

    var id: String { rawValue }
}

enum PhotoFilter: String, CaseIterable, Identifiable, Hashable {
    case all = "All"
    case photos = "Photos"
    case videos = "Videos"
    case screenshots = "Screenshots"

    var id: String { rawValue }
}

enum HubViewMode: String, Codable, CaseIterable, Identifiable, Hashable {
    case list = "List"
    case grid = "Grid"

    var id: String { rawValue }
}

enum FileTypeFilter: String, CaseIterable, Identifiable, Hashable {
    case all = "All"
    case docs = "Docs"
    case pdf = "PDF"
    case images = "Images"
    case videos = "Videos"
    case audio = "Audio"
    case archives = "Archives"
    case folders = "Folders"

    var id: String { rawValue }
}

enum SortField: String, Codable, CaseIterable, Identifiable, Hashable {
    case name = "Name"
    case date = "Date"
    case size = "Size"
    case kind = "Kind"

    var id: String { rawValue }
}

enum PrintMode: String, Codable, CaseIterable, Identifiable, Hashable {
    case hosted = "Hosted"
    case embedded = "Embedded"

    var id: String { rawValue }
}

enum AccentStyle: String, Codable, CaseIterable, Identifiable, Hashable {
    case finderBlue = "Finder Blue"
    case graphite = "Graphite"
    case teal = "Teal"
    case indigo = "Indigo"

    var id: String { rawValue }
}

enum ThemeMode: String, Codable, CaseIterable, Identifiable, Hashable {
    case system = "System"
    case light = "Light"
    case dark = "Dark"

    var id: String { rawValue }
}

enum ClipboardOp: String, Codable, Hashable {
    case copy = "COPY"
    case cut = "CUT"
}

struct CloudAccount: Codable, Identifiable, Hashable {
    var id: String = String(UUID().uuidString.prefix(8))
    var type: CloudAccountType = .koofr
    var displayName: String = ""
    var baseUrl: String = "https://app.koofr.net"
    var username: String = ""
    var secret: String = ""
    var port: Int = 443
    var rootPath: String = "/"
    var tenant: String = "common"
    var clientId: String = ""
    var clientSecret: String = ""
    var refreshToken: String = ""
    var tokenExpiryMs: Int64 = 0
    var isEnabled: Bool = true

    var label: String {
        displayName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? type.label : displayName
    }

    var usesItemIds: Bool {
        type == .googleDrive || type == .oneDrive
    }
}

struct RemoteRoot: Identifiable, Hashable {
    var id: String { "\(accountId)|\(mountName)|\(rootPathOrId)" }
    let accountId: String
    let mountName: String
    let rootPathOrId: String
    var mountId: String = ""
    var kind: CloudKind = .other
    var isPrimary: Bool = false
}

struct LocationRef: Codable, Hashable {
    var source: StorageSource
    var accountId: String = ""
    var mountName: String = ""
    var path: String = "/"
    var category: LibraryCategory? = nil

    var key: String {
        "\(source.rawValue)|\(accountId)|\(mountName)|\(path)|\(category?.rawValue ?? "")"
    }

    var isKoofrVirtualRoot: Bool {
        source == .remote && mountName.isEmpty && path == "__mounts__"
    }

    func displayTitle(localDownloadsPath: String, accounts: [CloudAccount] = []) -> String {
        switch source {
        case .category:
            return category?.label ?? "Library"
        case .local:
            let trimmed = path.hasSuffix("/") && path.count > 1 ? String(path.dropLast()) : path
            let dlTrimmed = localDownloadsPath.hasSuffix("/") ? String(localDownloadsPath.dropLast()) : localDownloadsPath
            if trimmed == dlTrimmed { return "Downloads" }
            if trimmed.isEmpty || trimmed == "/" { return "Macintosh HD" }
            return URL(fileURLWithPath: trimmed).lastPathComponent
        case .remote:
            let acc = accounts.first { $0.id == accountId }
            if isKoofrVirtualRoot { return acc?.label ?? "Koofr" }
            if path == "/" || path.isEmpty || path == "root" {
                return mountName.isEmpty ? (acc?.label ?? "Cloud") : mountName
            }
            if acc?.usesItemIds == true {
                return mountName.isEmpty ? (acc?.label ?? "Cloud") : mountName
            }
            let last = (path as NSString).lastPathComponent
            return last.isEmpty || last == "/" ? (acc?.label ?? "Cloud") : last
        }
    }
}

struct FileNode: Codable, Identifiable, Hashable {
    var id: String
    var source: StorageSource
    var accountId: String = ""
    var mountName: String = ""
    var path: String
    var remoteId: String = ""
    var name: String
    var isDir: Bool
    var sizeBytes: Int64 = 0
    var lastModifiedMs: Int64 = 0
    var eTag: String = ""
    var mimeType: String = ""
    var thumbnailUrl: String = ""
    var webUrl: String = ""

    var fileExtension: String {
        isDir ? "" : (name as NSString).pathExtension.lowercased()
    }

    var isHidden: Bool {
        name.hasPrefix(".")
    }

    var isOfficeDoc: Bool {
        let officeExts: Set<String> = ["doc", "docx", "xls", "xlsx", "ppt", "pptx", "odt", "ods", "odp", "rtf", "csv"]
        return officeExts.contains(fileExtension) || mimeType.hasPrefix("application/vnd.google-apps.")
    }

    var isPdf: Bool {
        fileExtension == "pdf" || mimeType == "application/pdf"
    }

    var isImage: Bool {
        let imgExts: Set<String> = ["png", "jpg", "jpeg", "webp", "gif", "bmp", "heic", "heif", "dng", "tiff"]
        return imgExts.contains(fileExtension) || mimeType.hasPrefix("image/")
    }

    var isVideo: Bool {
        let vidExts: Set<String> = ["mp4", "mkv", "mov", "avi", "webm", "3gp", "m4v"]
        return vidExts.contains(fileExtension) || mimeType.hasPrefix("video/")
    }

    var isAudio: Bool {
        let audExts: Set<String> = ["mp3", "wav", "m4a", "flac", "ogg", "aac", "opus"]
        return audExts.contains(fileExtension) || mimeType.hasPrefix("audio/")
    }

    var isZipArchive: Bool {
        fileExtension == "zip"
    }

    var isAnyArchive: Bool {
        let arcExts: Set<String> = ["zip", "rar", "7z", "tar", "gz", "bz2"]
        return arcExts.contains(fileExtension)
    }

    var isPrintable: Bool {
        let printExts: Set<String> = [
            "pdf", "png", "jpg", "jpeg", "webp", "gif", "bmp",
            "docx", "pptx", "xlsx", "xls", "txt", "md", "csv", "log"
        ]
        return printExts.contains(fileExtension)
    }

    var isGeminiFriendly: Bool {
        let gemExts: Set<String> = [
            "pdf", "txt", "md", "csv", "tsv", "doc", "docx", "rtf", "xls", "xlsx",
            "ppt", "pptx", "png", "jpg", "jpeg", "webp", "html", "json", "xml",
            "py", "js", "kt", "swift", "java", "c", "cpp", "sql", "sh"
        ]
        return gemExts.contains(fileExtension)
    }

    var kindLabel: String {
        if isDir { return "Folder" }
        if mimeType == "application/vnd.google-apps.document" { return "Google Doc" }
        if mimeType == "application/vnd.google-apps.spreadsheet" { return "Google Sheet" }
        if mimeType == "application/vnd.google-apps.presentation" { return "Google Slides" }
        if fileExtension == "pdf" { return "PDF" }
        if ["doc", "docx", "odt", "rtf"].contains(fileExtension) { return "Word" }
        if ["xls", "xlsx", "csv", "ods"].contains(fileExtension) { return "Sheet" }
        if ["ppt", "pptx", "odp"].contains(fileExtension) { return "Slides" }
        if isImage { return "Image" }
        if isVideo { return "Video" }
        if isAudio { return "Audio" }
        if ["txt", "md", "log"].contains(fileExtension) { return "Text" }
        if isAnyArchive { return "Archive" }
        return fileExtension.isEmpty ? "File" : fileExtension.uppercased()
    }

    var symbolName: String {
        if isDir { return "folder.fill" }
        if isPdf { return "doc.richtext.fill" }
        if isOfficeDoc { return "doc.text.fill" }
        if isImage { return "photo.fill" }
        if isVideo { return "film.fill" }
        if isAudio { return "music.note" }
        if isAnyArchive { return "doc.zipper" }
        return "doc.fill"
    }

    func targetFolderLocation() -> LocationRef {
        switch source {
        case .local, .category:
            return LocationRef(source: .local, path: path)
        case .remote:
            let nextPath = !remoteId.isEmpty ? remoteId : (path.hasSuffix("/") ? path : "\(path)/")
            return LocationRef(source: .remote, accountId: accountId, mountName: mountName, path: nextPath)
        }
    }
}

struct PhotoItem: Identifiable, Hashable {
    var id: String
    var localPath: String = ""
    var remoteUrl: String = ""
    var authHeader: String? = nil
    var name: String
    var bucketName: String = "Photos"
    var dateTakenMs: Int64 = 0
    var dateCreatedSource: String = ""
    var sizeBytes: Int64 = 0
    var width: Int = 0
    var height: Int = 0
    var durationMs: Int64 = 0
    var mimeType: String = "image/jpeg"
    var isVideo: Bool = false
    var isRemote: Bool = false
    var latitude: Double? = nil
    var longitude: Double? = nil
    var cameraModel: String = ""
    var sourceNode: FileNode? = nil

    var favoriteKey: String {
        isRemote ? "rem|\(id)" : "loc|\(localPath)|\(id)"
    }

    var hasGps: Bool {
        guard let lat = latitude, let lon = longitude else { return false }
        return !(lat == 0.0 && lon == 0.0)
    }

    var coordinate: CLLocationCoordinate2D? {
        guard hasGps, let lat = latitude, let lon = longitude else { return nil }
        return CLLocationCoordinate2D(latitude: lat, longitude: lon)
    }
}

struct PhotoAlbum: Identifiable, Hashable {
    var id: String { name }
    let name: String
    let cover: PhotoItem
    let count: Int
    let items: [PhotoItem]
}

struct PhotoExifInfo: Hashable {
    let fileName: String
    let dimensions: String
    let sizeText: String
    let dateTaken: String
    let camera: String
    let lensSettings: String
    let path: String
    var latitude: Double? = nil
    var longitude: Double? = nil
}

struct PinnedItem: Codable, Identifiable, Hashable {
    var id: String
    var label: String
    var source: StorageSource
    var accountId: String = ""
    var mountName: String = ""
    var path: String
    var remoteId: String = ""
    var isDir: Bool

    func toLocationRef() -> LocationRef {
        LocationRef(
            source: source == .category ? .local : source,
            accountId: accountId,
            mountName: mountName,
            path: (!remoteId.isEmpty && isDir) ? remoteId : path
        )
    }

    func toFileNode() -> FileNode {
        FileNode(
            id: "pin_node|\(id)",
            source: source,
            accountId: accountId,
            mountName: mountName,
            path: path,
            remoteId: remoteId,
            name: label,
            isDir: isDir
        )
    }
}

struct PendingEdit: Codable, Identifiable, Hashable {
    var id: String { "\(accountId)|\(remotePath)|\(remoteId)" }
    var accountId: String
    var mountName: String
    var remotePath: String
    var remoteId: String = ""
    var localFilePath: String
    var baselineModifiedMs: Int64
    var baselineSize: Int64
    var remoteETag: String = ""
    var mimeType: String = "application/octet-stream"

    var displayName: String {
        (remotePath as NSString).lastPathComponent
    }
}

struct TrashEntry: Codable, Identifiable, Hashable {
    var id: String { trashId }
    let trashId: String
    let originalPath: String
    let fileName: String
    let isDir: Bool
    let sizeBytes: Int64
    let deletedAtMs: Int64
}

struct StorageCategoryStat: Identifiable, Hashable {
    var id: LibraryCategory { category }
    let category: LibraryCategory
    let bytes: Int64
    let count: Int
}

struct DuplicateGroup: Identifiable, Hashable {
    var id: String { hashShort }
    let hashShort: String
    let sizeEach: Int64
    let files: [FileNode]
}

struct StorageAnalysisReport: Hashable {
    let totalBytes: Int64
    let freeBytes: Int64
    let usedBytes: Int64
    let categories: [StorageCategoryStat]
    let largestFiles: [FileNode]
    let duplicateGroups: [DuplicateGroup]
    let scannedCount: Int
}

struct ClipboardState: Hashable {
    let op: ClipboardOp
    let items: [FileNode]
}

struct BreadcrumbSegment: Identifiable, Hashable {
    var id: String { location.key + label }
    let label: String
    let location: LocationRef
}

struct HubConfig: Codable, Hashable {
    var printPortalUrl: String = ""
    var printMode: PrintMode = .embedded
    var defaultUploadAccountId: String = ""
    var defaultUploadMount: String = ""
    var viewMode: HubViewMode = .list
    var sortField: SortField = .name
    var sortAscending: Bool = true
    var accentStyle: AccentStyle = .finderBlue
    var themeMode: ThemeMode = .system
    var mapLayerStyle: MapLayerStyle = .street
    var useRecycleBin: Bool = true
    var showHiddenFiles: Bool = false
    var photoGridColumns: Int = 4
}

struct DeviceCodePrompt: Identifiable, Hashable {
    var id: String { userCode }
    let accountName: String
    let userCode: String
    let verificationUri: String
    let status: String
}

enum Formatters {
    static func bytes(_ bytes: Int64) -> String {
        if bytes <= 0 { return "0 B" }
        let units = ["B", "KB", "MB", "GB", "TB"]
        let digitGroups = min(Int(log10(Double(bytes)) / log10(1024.0)), units.count - 1)
        let value = Double(bytes) / pow(1024.0, Double(digitGroups))
        return digitGroups == 0 ? "\(bytes) B" : String(format: "%.1f %@", value, units[digitGroups])
    }

    static func date(_ ms: Int64) -> String {
        guard ms > 0 else { return "—" }
        let date = Date(timeIntervalSince1970: TimeInterval(ms) / 1000.0)
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        return formatter.string(from: date)
    }
}
