import Foundation
import CryptoKit
import AppKit

final class LocalRepository {
    static let shared = LocalRepository()
    private let fm = FileManager.default

    var homeDirectory: URL {
        fm.homeDirectoryForCurrentUser
    }

    var downloadsDirectory: URL {
        fm.urls(for: .downloadsDirectory, in: .userDomainMask).first ?? homeDirectory.appendingPathComponent("Downloads")
    }

    var documentsDirectory: URL {
        fm.urls(for: .documentDirectory, in: .userDomainMask).first ?? homeDirectory.appendingPathComponent("Documents")
    }

    var desktopDirectory: URL {
        fm.urls(for: .desktopDirectory, in: .userDomainMask).first ?? homeDirectory.appendingPathComponent("Desktop")
    }

    var stagingDirectory: URL {
        let dir = downloadsDirectory.appendingPathComponent("KoofrHub_Temp", isDirectory: true)
        try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    var recycleBinDirectory: URL {
        let appSupport = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask).first ?? homeDirectory
        let dir = appSupport.appendingPathComponent("KoofrHub/RecycleBin", isDirectory: true)
        try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    private var trashManifestURL: URL {
        recycleBinDirectory.appendingPathComponent("manifest.json")
    }

    private init() {}

    func listDirectory(at path: String, showHidden: Bool) -> [FileNode] {
        let url = URL(fileURLWithPath: path)
        let keys: [URLResourceKey] = [.isDirectoryKey, .fileSizeKey, .contentModificationDateKey, .contentTypeKey]
        guard let urls = try? fm.contentsOfDirectory(at: url, includingPropertiesForKeys: keys, options: []) else {
            return []
        }

        return urls.compactMap { itemUrl in
            let name = itemUrl.lastPathComponent
            if !showHidden && name.hasPrefix(".") { return nil }
            let vals = try? itemUrl.resourceValues(forKeys: Set(keys))
            let isDir = vals?.isDirectory ?? false
            let size = Int64(vals?.fileSize ?? 0)
            let modMs = Int64((vals?.contentModificationDate?.timeIntervalSince1970 ?? 0) * 1000)
            let mime = vals?.contentType?.preferredMIMEType ?? ""
            return FileNode(
                id: "loc|\(itemUrl.path)",
                source: .local,
                path: itemUrl.path,
                name: name,
                isDir: isDir,
                sizeBytes: size,
                lastModifiedMs: modMs,
                mimeType: mime
            )
        }
    }

    func listCategory(_ category: LibraryCategory, showHidden: Bool) -> [FileNode] {
        let rawRoots: [URL?] = [
            downloadsDirectory, documentsDirectory, desktopDirectory,
            fm.urls(for: .picturesDirectory, in: .userDomainMask).first,
            fm.urls(for: .moviesDirectory, in: .userDomainMask).first,
            fm.urls(for: .musicDirectory, in: .userDomainMask).first
        ]
        let roots = rawRoots.compactMap { $0 }
        var matched: [FileNode] = []
        let sevenDaysAgoMs = Int64((Date().timeIntervalSince1970 - 7 * 86400) * 1000)

        for root in roots {
            guard let enumerator = fm.enumerator(
                at: root,
                includingPropertiesForKeys: [.isDirectoryKey, .fileSizeKey, .contentModificationDateKey],
                options: showHidden ? [] : [.skipsHiddenFiles]
            ) else { continue }

            for case let fileUrl as URL in enumerator {
                if matched.count >= 500 { break }
                let keys: Set<URLResourceKey> = [.isDirectoryKey, .fileSizeKey, .contentModificationDateKey]
                let vals = try? fileUrl.resourceValues(forKeys: keys)
                if vals?.isDirectory == true { continue }
                let modMs = Int64((vals?.contentModificationDate?.timeIntervalSince1970 ?? 0) * 1000)
                let node = FileNode(
                    id: "cat|\(fileUrl.path)",
                    source: .category,
                    path: fileUrl.path,
                    name: fileUrl.lastPathComponent,
                    isDir: false,
                    sizeBytes: Int64(vals?.fileSize ?? 0),
                    lastModifiedMs: modMs
                )
                let include: Bool = {
                    switch category {
                    case .images: return node.isImage
                    case .videos: return node.isVideo
                    case .audio: return node.isAudio
                    case .documents: return node.isOfficeDoc || node.isPdf || ["txt", "md", "rtf"].contains(node.fileExtension)
                    case .archives: return node.isAnyArchive
                    case .recent: return modMs >= sevenDaysAgoMs
                    }
                }()
                if include { matched.append(node) }
            }
        }
        return matched.sorted { $0.lastModifiedMs > $1.lastModifiedMs }
    }

    func searchLocal(query: String, rootPath: String?, showHidden: Bool) -> [FileNode] {
        let needle = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !needle.isEmpty else { return [] }
        let searchRoots = rootPath != nil ? [URL(fileURLWithPath: rootPath!)] : [downloadsDirectory, documentsDirectory, desktopDirectory]
        var results: [FileNode] = []

        for root in searchRoots {
            guard let enumerator = fm.enumerator(
                at: root,
                includingPropertiesForKeys: [.isDirectoryKey, .fileSizeKey, .contentModificationDateKey],
                options: showHidden ? [] : [.skipsHiddenFiles]
            ) else { continue }

            for case let url as URL in enumerator {
                if results.count >= 250 { break }
                if url.lastPathComponent.lowercased().contains(needle) {
                    let vals = try? url.resourceValues(forKeys: [.isDirectoryKey, .fileSizeKey, .contentModificationDateKey])
                    results.append(FileNode(
                        id: "srch|\(url.path)",
                        source: .local,
                        path: url.path,
                        name: url.lastPathComponent,
                        isDir: vals?.isDirectory ?? false,
                        sizeBytes: Int64(vals?.fileSize ?? 0),
                        lastModifiedMs: Int64((vals?.contentModificationDate?.timeIntervalSince1970 ?? 0) * 1000)
                    ))
                }
            }
        }
        return results
    }

    func createFolder(in parentPath: String, name: String) throws {
        let target = URL(fileURLWithPath: parentPath).appendingPathComponent(name, isDirectory: true)
        try fm.createDirectory(at: target, withIntermediateDirectories: true)
    }

    func renameItem(at path: String, newName: String) throws -> String {
        let src = URL(fileURLWithPath: path)
        let dst = src.deletingLastPathComponent().appendingPathComponent(newName)
        try fm.moveItem(at: src, to: dst)
        return dst.path
    }

    func copyOrMove(items: [FileNode], toDirectory destDir: String, move: Bool) throws {
        let destFolder = URL(fileURLWithPath: destDir)
        for item in items {
            let src = URL(fileURLWithPath: item.path)
            var dst = destFolder.appendingPathComponent(src.lastPathComponent)
            if fm.fileExists(atPath: dst.path) {
                let stem = src.deletingPathExtension().lastPathComponent
                let ext = src.pathExtension
                let stamped = ext.isEmpty ? "\(stem)_copy" : "\(stem)_copy.\(ext)"
                dst = destFolder.appendingPathComponent(stamped)
            }
            if move {
                try fm.moveItem(at: src, to: dst)
            } else {
                try fm.copyItem(at: src, to: dst)
            }
        }
    }

    func deleteItem(at path: String, useRecycleBin: Bool) throws {
        let src = URL(fileURLWithPath: path)
        if !useRecycleBin {
            try fm.removeItem(at: src)
            return
        }
        let trashId = UUID().uuidString
        let vals = try? src.resourceValues(forKeys: [.isDirectoryKey, .fileSizeKey])
        let storedUrl = recycleBinDirectory.appendingPathComponent("\(trashId)_\(src.lastPathComponent)")
        try fm.moveItem(at: src, to: storedUrl)

        var entries = loadTrashEntries()
        entries.insert(TrashEntry(
            trashId: trashId,
            originalPath: path,
            fileName: src.lastPathComponent,
            isDir: vals?.isDirectory ?? false,
            sizeBytes: Int64(vals?.fileSize ?? 0),
            deletedAtMs: Int64(Date().timeIntervalSince1970 * 1000)
        ), at: 0)
        saveTrashEntries(entries)
    }

    func loadTrashEntries() -> [TrashEntry] {
        guard let data = try? Data(contentsOf: trashManifestURL),
              let entries = try? JSONDecoder().decode([TrashEntry].self, from: data) else {
            return []
        }
        return entries
    }

    private func saveTrashEntries(_ entries: [TrashEntry]) {
        if let data = try? JSONEncoder().encode(entries) {
            try? data.write(to: trashManifestURL)
        }
    }

    func restoreTrashEntry(_ entry: TrashEntry) throws {
        let storedUrl = recycleBinDirectory.appendingPathComponent("\(entry.trashId)_\(entry.fileName)")
        let originalUrl = URL(fileURLWithPath: entry.originalPath)
        try fm.createDirectory(at: originalUrl.deletingLastPathComponent(), withIntermediateDirectories: true)
        if fm.fileExists(atPath: storedUrl.path) {
            try fm.moveItem(at: storedUrl, to: originalUrl)
        }
        var entries = loadTrashEntries()
        entries.removeAll { $0.trashId == entry.trashId }
        saveTrashEntries(entries)
    }

    func emptyRecycleBin() {
        let entries = loadTrashEntries()
        for entry in entries {
            let storedUrl = recycleBinDirectory.appendingPathComponent("\(entry.trashId)_\(entry.fileName)")
            try? fm.removeItem(at: storedUrl)
        }
        saveTrashEntries([])
    }

    func compressToZip(items: [FileNode], destinationZipPath: String) throws {
        guard let first = items.first else { return }
        let parentDir = URL(fileURLWithPath: first.path).deletingLastPathComponent()
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/zip")
        process.currentDirectoryURL = parentDir
        var args = ["-r", destinationZipPath]
        args.append(contentsOf: items.map { URL(fileURLWithPath: $0.path).lastPathComponent })
        process.arguments = args
        try process.run()
        process.waitUntilExit()
    }

    func extractZip(at zipPath: String) throws {
        let zipUrl = URL(fileURLWithPath: zipPath)
        let targetDir = zipUrl.deletingLastPathComponent().appendingPathComponent(zipUrl.deletingPathExtension().lastPathComponent, isDirectory: true)
        try fm.createDirectory(at: targetDir, withIntermediateDirectories: true)
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/unzip")
        process.arguments = ["-o", zipPath, "-d", targetDir.path]
        try process.run()
        process.waitUntilExit()
    }

    func sha256Hex(for path: String) -> String {
        guard let data = try? Data(contentsOf: URL(fileURLWithPath: path), options: .mappedIfSafe) else {
            return "Unavailable"
        }
        let digest = SHA256.hash(data: data)
        return digest.map { String(format: "%02x", $0) }.joined()
    }

    func analyzeStorage() -> StorageAnalysisReport {
        let attrs = try? fm.attributesOfFileSystem(forPath: homeDirectory.path)
        let total = (attrs?[.systemSize] as? NSNumber)?.int64Value ?? 0
        let free = (attrs?[.systemFreeSize] as? NSNumber)?.int64Value ?? 0
        let used = max(0, total - free)

        var catBytes: [LibraryCategory: Int64] = [:]
        var catCounts: [LibraryCategory: Int] = [:]
        var allFiles: [FileNode] = []
        var sizeBuckets: [Int64: [FileNode]] = [:]

        let roots = [downloadsDirectory, documentsDirectory, desktopDirectory]
        for root in roots {
            guard let enumerator = fm.enumerator(
                at: root,
                includingPropertiesForKeys: [.isDirectoryKey, .fileSizeKey, .contentModificationDateKey],
                options: [.skipsHiddenFiles]
            ) else { continue }

            for case let url as URL in enumerator {
                if allFiles.count >= 4000 { break }
                let vals = try? url.resourceValues(forKeys: [.isDirectoryKey, .fileSizeKey, .contentModificationDateKey])
                if vals?.isDirectory == true { continue }
                let size = Int64(vals?.fileSize ?? 0)
                let node = FileNode(
                    id: "ana|\(url.path)",
                    source: .local,
                    path: url.path,
                    name: url.lastPathComponent,
                    isDir: false,
                    sizeBytes: size,
                    lastModifiedMs: Int64((vals?.contentModificationDate?.timeIntervalSince1970 ?? 0) * 1000)
                )
                allFiles.append(node)
                if size > 10_240 {
                    sizeBuckets[size, default: []].append(node)
                }

                let cat: LibraryCategory = {
                    if node.isImage { return .images }
                    if node.isVideo { return .videos }
                    if node.isAudio { return .audio }
                    if node.isAnyArchive { return .archives }
                    return .documents
                }()
                catBytes[cat, default: 0] += size
                catCounts[cat, default: 0] += 1
            }
        }

        let categories = LibraryCategory.allCases.filter { $0 != .recent }.map {
            StorageCategoryStat(category: $0, bytes: catBytes[$0] ?? 0, count: catCounts[$0] ?? 0)
        }
        let largest = Array(allFiles.sorted { $0.sizeBytes > $1.sizeBytes }.prefix(50))

        var dupGroups: [DuplicateGroup] = []
        for (size, candidates) in sizeBuckets where candidates.count > 1 {
            var byHash: [String: [FileNode]] = [:]
            for file in candidates.prefix(20) {
                let hash = sha256Hex(for: file.path)
                byHash[hash, default: []].append(file)
            }
            for (hash, group) in byHash where group.count > 1 {
                dupGroups.append(DuplicateGroup(hashShort: String(hash.prefix(12)), sizeEach: size, files: group))
            }
        }

        return StorageAnalysisReport(
            totalBytes: total,
            freeBytes: free,
            usedBytes: used,
            categories: categories,
            largestFiles: largest,
            duplicateGroups: dupGroups.sorted { $0.sizeEach > $1.sizeEach },
            scannedCount: allFiles.count
        )
    }
}
