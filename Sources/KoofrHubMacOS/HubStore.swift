import Foundation
import SwiftUI

@MainActor
final class HubStore: ObservableObject {
    @Published var selectedSection: HubSection = .home
    @Published var photoSubTab: PhotoSubTab = .timeline
    @Published var photoFilter: PhotoFilter = .all
    @Published var searchScope: SearchScope = .folder
    @Published var fileTypeFilter: FileTypeFilter = .all
    @Published var searchQuery: String = ""

    @Published var config: HubConfig
    @Published var accounts: [CloudAccount]
    @Published var remoteRoots: [RemoteRoot] = []
    @Published var pinnedItems: [PinnedItem]
    @Published var pendingEdits: [PendingEdit]
    @Published var photoFavorites: Set<String>

    @Published var currentLocation: LocationRef
    @Published var navigationHistory: [LocationRef] = []
    @Published var nodes: [FileNode] = []
    @Published var selectedNodeIds: Set<String> = []
    @Published var isMultiSelectMode: Bool = false
    @Published var clipboard: ClipboardState? = nil

    @Published var photos: [PhotoItem] = []
    @Published var albums: [PhotoAlbum] = []
    @Published var trashEntries: [TrashEntry] = []
    @Published var storageReport: StorageAnalysisReport? = nil

    @Published var isLoading: Bool = false
    @Published var statusBanner: String? = nil
    @Published var activePrintFileUrl: URL? = nil
    @Published var showPrintSheet: Bool = false
    @Published var showAccountSheet: Bool = false
    @Published var showSettingsSheet: Bool = false
    @Published var showAnalyzerSheet: Bool = false
    @Published var showRecycleBinSheet: Bool = false
    @Published var inspectedNode: FileNode? = nil
    @Published var inspectedPhoto: PhotoItem? = nil

    private let keychain = KeychainStore.shared
    private let localRepo = LocalRepository.shared
    private let remoteRepo = RemoteStorageService.shared
    private let mediaRepo = MediaRepository.shared

    init() {
        let savedConfig = KeychainStore.shared.loadConfig()
        let savedAccounts = KeychainStore.shared.loadAccounts()
        self.config = savedConfig
        self.accounts = savedAccounts
        self.pinnedItems = KeychainStore.shared.loadPins()
        self.pendingEdits = KeychainStore.shared.loadPendingEdits()
        self.photoFavorites = KeychainStore.shared.loadPhotoFavorites()
        self.currentLocation = LocationRef(source: .local, path: LocalRepository.shared.downloadsDirectory.path)
        self.trashEntries = LocalRepository.shared.loadTrashEntries()
    }

    func bootstrap() async {
        await refreshCurrentLocation()
        await refreshRemoteRoots()
        scanPhotos()
    }

    // MARK: - Navigation & Listing
    func navigate(to location: LocationRef, recordHistory: Bool = true) async {
        if recordHistory && currentLocation != location {
            navigationHistory.append(currentLocation)
        }
        currentLocation = location
        selectedSection = .files
        selectedNodeIds.removeAll()
        isMultiSelectMode = false
        await refreshCurrentLocation()
    }

    func navigateBack() async {
        guard let prev = navigationHistory.popLast() else { return }
        await navigate(to: prev, recordHistory: false)
    }

    func breadcrumbs() -> [BreadcrumbSegment] {
        var segments: [BreadcrumbSegment] = []
        if currentLocation.source == .local {
            let url = URL(fileURLWithPath: currentLocation.path)
            var cursor = url
            var chain: [URL] = []
            while cursor.path != "/" && !cursor.path.isEmpty {
                chain.insert(cursor, at: 0)
                cursor = cursor.deletingLastPathComponent()
            }
            for item in chain {
                segments.append(BreadcrumbSegment(
                    label: item.lastPathComponent,
                    location: LocationRef(source: .local, path: item.path)
                ))
            }
        } else if currentLocation.source == .remote {
            let acc = accounts.first { $0.id == currentLocation.accountId }
            segments.append(BreadcrumbSegment(
                label: acc?.label ?? "Cloud",
                location: LocationRef(source: .remote, accountId: currentLocation.accountId, mountName: currentLocation.mountName, path: "/")
            ))
            if currentLocation.path != "/" && currentLocation.path != "root" && !currentLocation.path.isEmpty {
                segments.append(BreadcrumbSegment(
                    label: currentLocation.displayTitle(localDownloadsPath: localRepo.downloadsDirectory.path, accounts: accounts),
                    location: currentLocation
                ))
            }
        } else if let cat = currentLocation.category {
            segments.append(BreadcrumbSegment(label: cat.label, location: currentLocation))
        }
        return segments
    }

    func refreshCurrentLocation() async {
        isLoading = true
        defer { isLoading = false }

        do {
            if !searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && searchScope == .device {
                let raw = localRepo.searchLocal(query: searchQuery, rootPath: nil, showHidden: config.showHiddenFiles)
                nodes = applySortAndFilter(raw)
                return
            }

            switch currentLocation.source {
            case .local:
                let raw = localRepo.listDirectory(at: currentLocation.path, showHidden: config.showHiddenFiles)
                nodes = applySortAndFilter(raw)
            case .category:
                let raw = localRepo.listCategory(currentLocation.category ?? .recent, showHidden: config.showHiddenFiles)
                nodes = applySortAndFilter(raw)
            case .remote:
                guard let acc = accounts.first(where: { $0.id == currentLocation.accountId }) else {
                    nodes = []
                    return
                }
                let raw = try await remoteRepo.listFolder(account: acc, location: currentLocation)
                nodes = applySortAndFilter(raw)
            }
        } catch {
            statusBanner = "Error: \(error.localizedDescription)"
        }
    }

    func applySortAndFilter(_ input: [FileNode]) -> [FileNode] {
        var list = input
        let q = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if !q.isEmpty && searchScope == .folder {
            list = list.filter { $0.name.lowercased().contains(q) }
        }

        switch fileTypeFilter {
        case .all: break
        case .docs: list = list.filter { $0.isOfficeDoc }
        case .pdf: list = list.filter { $0.isPdf }
        case .images: list = list.filter { $0.isImage }
        case .videos: list = list.filter { $0.isVideo }
        case .audio: list = list.filter { $0.isAudio }
        case .archives: list = list.filter { $0.isAnyArchive }
        case .folders: list = list.filter { $0.isDir }
        }

        list.sort { a, b in
            if a.isDir != b.isDir { return a.isDir && !b.isDir }
            let cmp: Bool = {
                switch config.sortField {
                case .name: return a.name.localizedStandardCompare(b.name) == .orderedAscending
                case .date: return a.lastModifiedMs < b.lastModifiedMs
                case .size: return a.sizeBytes < b.sizeBytes
                case .kind: return a.kindLabel < b.kindLabel
                }
            }()
            return config.sortAscending ? cmp : !cmp
        }
        return list
    }

    // MARK: - Accounts
    func saveAccount(_ account: CloudAccount) {
        if let idx = accounts.firstIndex(where: { $0.id == account.id }) {
            accounts[idx] = account
        } else {
            accounts.append(account)
        }
        keychain.saveAccounts(accounts)
        Task { await refreshRemoteRoots() }
    }

    func deleteAccount(_ account: CloudAccount) {
        accounts.removeAll { $0.id == account.id }
        keychain.saveAccounts(accounts)
        Task { await refreshRemoteRoots() }
    }

    func refreshRemoteRoots() async {
        var discovered: [RemoteRoot] = []
        for acc in accounts where acc.isEnabled {
            if let roots = try? await remoteRepo.discoverRoots(for: acc) {
                discovered.append(contentsOf: roots)
            }
        }
        remoteRoots = discovered
    }

    // MARK: - File Actions & Staging
    func openNode(_ node: FileNode) async {
        if node.isDir {
            await navigate(to: node.targetFolderLocation())
            return
        }
        if node.source == .local || node.source == .category {
            ActionRouter.shared.openWithDefaultApp(localPath: node.path)
            return
        }
        await stageRemoteNode(node, openAfterDownload: true)
    }

    func stageRemoteNode(_ node: FileNode, openAfterDownload: Bool = false) async {
        guard let acc = accounts.first(where: { $0.id == node.accountId }) else { return }
        isLoading = true
        defer { isLoading = false }
        let targetUrl = localRepo.stagingDirectory.appendingPathComponent(node.name)
        do {
            try await remoteRepo.downloadFile(account: acc, node: node, to: targetUrl)
            let attrs = try? FileManager.default.attributesOfItem(atPath: targetUrl.path)
            let size = (attrs?[.size] as? NSNumber)?.int64Value ?? node.sizeBytes
            let modMs = Int64(((attrs?[.modificationDate] as? Date)?.timeIntervalSince1970 ?? Date().timeIntervalSince1970) * 1000)

            let edit = PendingEdit(
                accountId: acc.id,
                mountName: node.mountName,
                remotePath: node.path,
                remoteId: node.remoteId,
                localFilePath: targetUrl.path,
                baselineModifiedMs: modMs,
                baselineSize: size,
                mimeType: node.mimeType
            )
            pendingEdits.removeAll { $0.id == edit.id }
            pendingEdits.insert(edit, at: 0)
            keychain.savePendingEdits(pendingEdits)
            statusBanner = "Staged \(node.name) to KoofrHub_Temp"
            if openAfterDownload {
                ActionRouter.shared.openWithDefaultApp(localPath: targetUrl.path)
            }
        } catch {
            statusBanner = "Download failed: \(error.localizedDescription)"
        }
    }

    func uploadLocalNodeToDefaultCloud(_ node: FileNode) async {
        guard let targetAcc = accounts.first(where: { $0.id == config.defaultUploadAccountId }) ?? accounts.first else {
            statusBanner = "No cloud account configured for upload."
            return
        }
        isLoading = true
        defer { isLoading = false }
        let targetLoc = LocationRef(
            source: .remote,
            accountId: targetAcc.id,
            mountName: config.defaultUploadMount,
            path: targetAcc.usesItemIds ? "root" : "/"
        )
        do {
            try await remoteRepo.uploadFile(account: targetAcc, localUrl: URL(fileURLWithPath: node.path), targetFolder: targetLoc)
            statusBanner = "Uploaded \(node.name) to \(targetAcc.label)"
        } catch {
            statusBanner = "Upload failed: \(error.localizedDescription)"
        }
    }

    func syncPendingEdit(_ edit: PendingEdit) async {
        guard let acc = accounts.first(where: { $0.id == edit.accountId }) else { return }
        isLoading = true
        defer { isLoading = false }
        let parentRemote = (edit.remotePath as NSString).deletingLastPathComponent
        let targetLoc = LocationRef(source: .remote, accountId: acc.id, mountName: edit.mountName, path: parentRemote.isEmpty ? "/" : parentRemote)
        do {
            try await remoteRepo.uploadFile(account: acc, localUrl: URL(fileURLWithPath: edit.localFilePath), targetFolder: targetLoc)
            pendingEdits.removeAll { $0.id == edit.id }
            keychain.savePendingEdits(pendingEdits)
            statusBanner = "Synced \(edit.displayName) back to cloud"
        } catch {
            statusBanner = "Sync failed: \(error.localizedDescription)"
        }
    }

    func dismissPendingEdit(_ edit: PendingEdit) {
        pendingEdits.removeAll { $0.id == edit.id }
        keychain.savePendingEdits(pendingEdits)
    }

    func openInPrintTool(_ node: FileNode) async {
        if node.source == .remote {
            guard let acc = accounts.first(where: { $0.id == node.accountId }) else { return }
            let targetUrl = localRepo.stagingDirectory.appendingPathComponent(node.name)
            try? await remoteRepo.downloadFile(account: acc, node: node, to: targetUrl)
            activePrintFileUrl = targetUrl
        } else {
            activePrintFileUrl = URL(fileURLWithPath: node.path)
        }
        if config.printMode == .hosted && !config.printPortalUrl.isEmpty {
            ActionRouter.shared.openExternalUrl(config.printPortalUrl)
        } else {
            showPrintSheet = true
        }
    }

    func createNewFolder(name: String) async {
        guard currentLocation.source == .local else { return }
        try? localRepo.createFolder(in: currentLocation.path, name: name)
        await refreshCurrentLocation()
    }

    func renameNode(_ node: FileNode, newName: String) async {
        guard node.source == .local || node.source == .category else { return }
        _ = try? localRepo.renameItem(at: node.path, newName: newName)
        await refreshCurrentLocation()
    }

    func deleteNode(_ node: FileNode) async {
        if node.source == .remote {
            if let acc = accounts.first(where: { $0.id == node.accountId }) {
                try? await remoteRepo.deleteRemoteNode(account: acc, node: node)
            }
        } else {
            try? localRepo.deleteItem(at: node.path, useRecycleBin: config.useRecycleBin)
            trashEntries = localRepo.loadTrashEntries()
        }
        await refreshCurrentLocation()
    }

    func pasteClipboard() async {
        guard let clip = clipboard, currentLocation.source == .local else { return }
        try? localRepo.copyOrMove(items: clip.items, toDirectory: currentLocation.path, move: clip.op == .cut)
        if clip.op == .cut { clipboard = nil }
        await refreshCurrentLocation()
    }

    func compressNode(_ node: FileNode) async {
        guard node.source != .remote else { return }
        let zipPath = "\(node.path).zip"
        try? localRepo.compressToZip(items: [node], destinationZipPath: zipPath)
        await refreshCurrentLocation()
    }

    func extractNode(_ node: FileNode) async {
        guard node.isZipArchive && node.source != .remote else { return }
        try? localRepo.extractZip(at: node.path)
        await refreshCurrentLocation()
    }

    // MARK: - Pins & Config
    func togglePin(for node: FileNode) {
        if let idx = pinnedItems.firstIndex(where: { $0.path == node.path && $0.accountId == node.accountId }) {
            pinnedItems.remove(at: idx)
        } else {
            pinnedItems.append(PinnedItem(
                id: UUID().uuidString,
                label: node.name,
                source: node.source,
                accountId: node.accountId,
                mountName: node.mountName,
                path: node.path,
                remoteId: node.remoteId,
                isDir: node.isDir
            ))
        }
        keychain.savePins(pinnedItems)
    }

    func isPinned(_ node: FileNode) -> Bool {
        pinnedItems.contains { $0.path == node.path && $0.accountId == node.accountId }
    }

    func updateConfig(_ mutate: (inout HubConfig) -> Void) {
        mutate(&config)
        keychain.saveConfig(config)
        Task { await refreshCurrentLocation() }
    }

    // MARK: - Photos & Storage Analyzer
    func scanPhotos() {
        let scanned = mediaRepo.scanLocalPhotos()
        self.photos = scanned
        self.albums = mediaRepo.buildAlbums(from: scanned)
    }

    func togglePhotoFavorite(_ photo: PhotoItem) {
        let key = photo.favoriteKey
        if photoFavorites.contains(key) {
            photoFavorites.remove(key)
        } else {
            photoFavorites.insert(key)
        }
        keychain.savePhotoFavorites(photoFavorites)
    }

    func runStorageAnalysis() {
        storageReport = localRepo.analyzeStorage()
    }

    func restoreTrash(_ entry: TrashEntry) async {
        try? localRepo.restoreTrashEntry(entry)
        trashEntries = localRepo.loadTrashEntries()
        await refreshCurrentLocation()
    }

    func emptyTrash() {
        localRepo.emptyRecycleBin()
        trashEntries = []
    }
}
