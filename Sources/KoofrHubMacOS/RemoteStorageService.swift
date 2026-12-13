import Foundation

final class RemoteStorageService {
    static let shared = RemoteStorageService()
    private let session: URLSession

    private init() {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 30
        config.timeoutIntervalForResource = 120
        self.session = URLSession(configuration: config)
    }

    // MARK: - Discover Mounts / Roots
    func discoverRoots(for account: CloudAccount) async throws -> [RemoteRoot] {
        switch account.type {
        case .koofr:
            return try await discoverKoofrMounts(account: account)
        case .webdav:
            return [RemoteRoot(accountId: account.id, mountName: account.label, rootPathOrId: account.rootPath.isEmpty ? "/" : account.rootPath, kind: .other, isPrimary: true)]
        case .googleDrive:
            return [RemoteRoot(accountId: account.id, mountName: account.label, rootPathOrId: "root", kind: .gdrive, isPrimary: true)]
        case .oneDrive:
            return [RemoteRoot(accountId: account.id, mountName: account.label, rootPathOrId: "root", kind: .onedrive, isPrimary: true)]
        case .ftp, .ftps, .sftp:
            return [RemoteRoot(accountId: account.id, mountName: account.label, rootPathOrId: account.rootPath.isEmpty ? "/" : account.rootPath, kind: .other, isPrimary: true)]
        }
    }

    private func discoverKoofrMounts(account: CloudAccount) async throws -> [RemoteRoot] {
        let base = account.baseUrl.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        guard let url = URL(string: "\(base)/api/v2/mounts") else { throw URLError(.badURL) }
        var req = URLRequest(url: url)
        req.setValue(basicAuthHeader(user: account.username, pass: account.secret), forHTTPHeaderField: "Authorization")
        let (data, _) = try await session.data(for: req)

        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let mounts = json["mounts"] as? [[String: Any]] else {
            return [RemoteRoot(accountId: account.id, mountName: "Koofr", rootPathOrId: "/", kind: .koofr, isPrimary: true)]
        }

        return mounts.compactMap { m in
            guard let id = m["id"] as? String, let name = m["name"] as? String else { return nil }
            let typeStr = (m["type"] as? String ?? "").lowercased()
            let kind: CloudKind = {
                if typeStr.contains("gdrive") || typeStr.contains("google") { return .gdrive }
                if typeStr.contains("onedrive") { return .onedrive }
                if typeStr.contains("dropbox") { return .dropbox }
                if typeStr.contains("primary") || typeStr.contains("koofr") { return .koofr }
                return .other
            }()
            let isPrimary = (m["isPrimary"] as? Bool) ?? (kind == .koofr)
            return RemoteRoot(accountId: account.id, mountName: name, rootPathOrId: "/", mountId: id, kind: kind, isPrimary: isPrimary)
        }
    }

    // MARK: - List Folder
    func listFolder(account: CloudAccount, location: LocationRef) async throws -> [FileNode] {
        switch account.type {
        case .koofr:
            return try await listKoofrFolder(account: account, location: location)
        case .webdav:
            return try await listWebDavFolder(account: account, path: location.path)
        case .googleDrive:
            return try await listGoogleDriveFolder(account: account, folderId: location.path.isEmpty ? "root" : location.path)
        case .oneDrive:
            return try await listOneDriveFolder(account: account, itemId: location.path.isEmpty ? "root" : location.path)
        case .ftp, .ftps, .sftp:
            return []
        }
    }

    private func listKoofrFolder(account: CloudAccount, location: LocationRef) async throws -> [FileNode] {
        let roots = try await discoverKoofrMounts(account: account)
        if location.isKoofrVirtualRoot {
            return roots.map { r in
                FileNode(
                    id: "mount|\(account.id)|\(r.mountId)",
                    source: .remote,
                    accountId: account.id,
                    mountName: r.mountName,
                    path: "/",
                    remoteId: "/",
                    name: r.mountName,
                    isDir: true
                )
            }
        }

        let mount = roots.first { $0.mountName == location.mountName } ?? roots.first { $0.isPrimary } ?? roots.first
        guard let activeMount = mount else { return [] }
        let base = account.baseUrl.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        let cleanPath = location.path.isEmpty ? "/" : location.path
        var comps = URLComponents(string: "\(base)/api/v2/mounts/\(activeMount.mountId)/files/list")
        comps?.queryItems = [URLQueryItem(name: "path", value: cleanPath)]
        guard let url = comps?.url else { throw URLError(.badURL) }

        var req = URLRequest(url: url)
        req.setValue(basicAuthHeader(user: account.username, pass: account.secret), forHTTPHeaderField: "Authorization")
        let (data, _) = try await session.data(for: req)

        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let files = json["files"] as? [[String: Any]] else {
            return []
        }

        return files.compactMap { f in
            guard let name = f["name"] as? String else { return nil }
            let type = f["type"] as? String ?? "file"
            let isDir = type == "dir"
            let size = (f["size"] as? NSNumber)?.int64Value ?? 0
            let mod = (f["modified"] as? NSNumber)?.int64Value ?? 0
            let childPath = cleanPath == "/" ? "/\(name)" : "\(cleanPath.trimmingCharacters(in: CharacterSet(charactersIn: "/")))/\(name)"
            let normalizedPath = childPath.hasPrefix("/") ? childPath : "/\(childPath)"
            return FileNode(
                id: "koofr|\(account.id)|\(activeMount.mountId)|\(normalizedPath)",
                source: .remote,
                accountId: account.id,
                mountName: activeMount.mountName,
                path: normalizedPath,
                name: name,
                isDir: isDir,
                sizeBytes: size,
                lastModifiedMs: mod,
                mimeType: f["contentType"] as? String ?? ""
            )
        }
    }

    private func listWebDavFolder(account: CloudAccount, path: String) async throws -> [FileNode] {
        let base = account.baseUrl.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        let rel = path.hasPrefix("/") ? path : "/\(path)"
        guard let url = URL(string: base + (rel.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? rel)) else {
            throw URLError(.badURL)
        }
        var req = URLRequest(url: url)
        req.httpMethod = "PROPFIND"
        req.setValue("1", forHTTPHeaderField: "Depth")
        req.setValue(basicAuthHeader(user: account.username, pass: account.secret), forHTTPHeaderField: "Authorization")
        let (data, _) = try await session.data(for: req)
        let xml = String(data: data, encoding: .utf8) ?? ""
        return parseSimpleWebDavXml(xml: xml, account: account, requestPath: rel)
    }

    private func parseSimpleWebDavXml(xml: String, account: CloudAccount, requestPath: String) -> [FileNode] {
        let blocks = xml.components(separatedBy: "<d:response>").dropFirst()
        var nodes: [FileNode] = []
        for block in blocks {
            guard let hrefStart = block.range(of: "<d:href>"),
                  let hrefEnd = block.range(of: "</d:href>", range: hrefStart.upperBound..<block.endIndex) else { continue }
            let rawHref = String(block[hrefStart.upperBound..<hrefEnd.lowerBound]).removingPercentEncoding ?? ""
            let cleanHref = rawHref.hasSuffix("/") && rawHref.count > 1 ? String(rawHref.dropLast()) : rawHref
            let cleanReq = requestPath.hasSuffix("/") && requestPath.count > 1 ? String(requestPath.dropLast()) : requestPath
            if cleanHref.hasSuffix(cleanReq) && cleanHref.count <= cleanReq.count + 1 { continue }
            let name = (cleanHref as NSString).lastPathComponent
            if name.isEmpty { continue }
            let isDir = block.contains("<d:collection") || rawHref.hasSuffix("/")
            nodes.append(FileNode(
                id: "dav|\(account.id)|\(cleanHref)",
                source: .remote,
                accountId: account.id,
                mountName: account.label,
                path: cleanHref,
                name: name,
                isDir: isDir
            ))
        }
        return nodes
    }

    private func listGoogleDriveFolder(account: CloudAccount, folderId: String) async throws -> [FileNode] {
        var comps = URLComponents(string: "https://www.googleapis.com/drive/v3/files")
        comps?.queryItems = [
            URLQueryItem(name: "q", value: "'\(folderId)' in parents and trashed = false"),
            URLQueryItem(name: "fields", value: "files(id,name,mimeType,size,modifiedTime,webViewLink,thumbnailLink)"),
            URLQueryItem(name: "pageSize", value: "200")
        ]
        guard let url = comps?.url else { throw URLError(.badURL) }
        var req = URLRequest(url: url)
        req.setValue("Bearer \(account.secret)", forHTTPHeaderField: "Authorization")
        let (data, _) = try await session.data(for: req)
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let files = json["files"] as? [[String: Any]] else { return [] }

        return files.compactMap { f in
            guard let id = f["id"] as? String, let name = f["name"] as? String else { return nil }
            let mime = f["mimeType"] as? String ?? ""
            let isDir = mime == "application/vnd.google-apps.folder"
            let size = Int64(f["size"] as? String ?? "0") ?? 0
            return FileNode(
                id: "gd|\(account.id)|\(id)",
                source: .remote,
                accountId: account.id,
                mountName: account.label,
                path: id,
                remoteId: id,
                name: name,
                isDir: isDir,
                sizeBytes: size,
                mimeType: mime,
                thumbnailUrl: f["thumbnailLink"] as? String ?? "",
                webUrl: f["webViewLink"] as? String ?? ""
            )
        }
    }

    private func listOneDriveFolder(account: CloudAccount, itemId: String) async throws -> [FileNode] {
        let endpoint = itemId == "root"
            ? "https://graph.microsoft.com/v1.0/me/drive/root/children"
            : "https://graph.microsoft.com/v1.0/me/drive/items/\(itemId)/children"
        guard let url = URL(string: endpoint) else { throw URLError(.badURL) }
        var req = URLRequest(url: url)
        req.setValue("Bearer \(account.secret)", forHTTPHeaderField: "Authorization")
        let (data, _) = try await session.data(for: req)
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let values = json["value"] as? [[String: Any]] else { return [] }

        return values.compactMap { f in
            guard let id = f["id"] as? String, let name = f["name"] as? String else { return nil }
            let isDir = f["folder"] != nil
            let size = (f["size"] as? NSNumber)?.int64Value ?? 0
            return FileNode(
                id: "od|\(account.id)|\(id)",
                source: .remote,
                accountId: account.id,
                mountName: account.label,
                path: id,
                remoteId: id,
                name: name,
                isDir: isDir,
                sizeBytes: size,
                webUrl: f["webUrl"] as? String ?? ""
            )
        }
    }

    // MARK: - Download & Upload
    func downloadFile(account: CloudAccount, node: FileNode, to destinationUrl: URL) async throws {
        let req = try buildDownloadRequest(account: account, node: node)
        let (tempUrl, _) = try await session.download(for: req)
        if FileManager.default.fileExists(atPath: destinationUrl.path) {
            try FileManager.default.removeItem(at: destinationUrl)
        }
        try FileManager.default.moveItem(at: tempUrl, to: destinationUrl)
    }

    func uploadFile(account: CloudAccount, localUrl: URL, targetFolder: LocationRef) async throws {
        let data = try Data(contentsOf: localUrl)
        let fileName = localUrl.lastPathComponent

        switch account.type {
        case .koofr:
            let roots = try await discoverKoofrMounts(account: account)
            let mount = roots.first { $0.mountName == targetFolder.mountName } ?? roots.first { $0.isPrimary } ?? roots.first
            guard let activeMount = mount else { throw URLError(.cannotFindHost) }
            let base = account.baseUrl.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
            var comps = URLComponents(string: "\(base)/content/api/v2/mounts/\(activeMount.mountId)/files/put")
            comps?.queryItems = [
                URLQueryItem(name: "path", value: targetFolder.path.isEmpty ? "/" : targetFolder.path),
                URLQueryItem(name: "filename", value: fileName),
                URLQueryItem(name: "overwrite", value: "true")
            ]
            guard let url = comps?.url else { throw URLError(.badURL) }
            var req = URLRequest(url: url)
            req.httpMethod = "POST"
            req.setValue(basicAuthHeader(user: account.username, pass: account.secret), forHTTPHeaderField: "Authorization")
            req.setValue("application/octet-stream", forHTTPHeaderField: "Content-Type")
            req.httpBody = data
            _ = try await session.data(for: req)

        case .webdav:
            let base = account.baseUrl.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
            let dir = targetFolder.path.hasSuffix("/") ? targetFolder.path : "\(targetFolder.path)/"
            let full = base + dir + (fileName.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? fileName)
            guard let url = URL(string: full) else { throw URLError(.badURL) }
            var req = URLRequest(url: url)
            req.httpMethod = "PUT"
            req.setValue(basicAuthHeader(user: account.username, pass: account.secret), forHTTPHeaderField: "Authorization")
            req.httpBody = data
            _ = try await session.data(for: req)

        case .googleDrive:
            let parentId = targetFolder.path.isEmpty ? "root" : targetFolder.path
            let boundary = "Boundary-\(UUID().uuidString)"
            guard let url = URL(string: "https://www.googleapis.com/upload/drive/v3/files?uploadType=multipart") else { throw URLError(.badURL) }
            var req = URLRequest(url: url)
            req.httpMethod = "POST"
            req.setValue("Bearer \(account.secret)", forHTTPHeaderField: "Authorization")
            req.setValue("multipart/related; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")

            var body = Data()
            let meta = "{\"name\": \"\(fileName)\", \"parents\": [\"\(parentId)\"]}"
            body.append("--\(boundary)\r\nContent-Type: application/json; charset=UTF-8\r\n\r\n\(meta)\r\n".data(using: .utf8)!)
            body.append("--\(boundary)\r\nContent-Type: application/octet-stream\r\n\r\n".data(using: .utf8)!)
            body.append(data)
            body.append("\r\n--\(boundary)--\r\n".data(using: .utf8)!)
            req.httpBody = body
            _ = try await session.data(for: req)

        case .oneDrive:
            let parentId = targetFolder.path.isEmpty ? "root" : targetFolder.path
            let encoded = fileName.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? fileName
            let endpoint = parentId == "root"
                ? "https://graph.microsoft.com/v1.0/me/drive/root:/\(encoded):/content"
                : "https://graph.microsoft.com/v1.0/me/drive/items/\(parentId):/\(encoded):/content"
            guard let url = URL(string: endpoint) else { throw URLError(.badURL) }
            var req = URLRequest(url: url)
            req.httpMethod = "PUT"
            req.setValue("Bearer \(account.secret)", forHTTPHeaderField: "Authorization")
            req.httpBody = data
            _ = try await session.data(for: req)

        case .ftp, .ftps, .sftp:
            break
        }
    }

    func deleteRemoteNode(account: CloudAccount, node: FileNode) async throws {
        switch account.type {
        case .koofr:
            let roots = try await discoverKoofrMounts(account: account)
            let mount = roots.first { $0.mountName == node.mountName } ?? roots.first { $0.isPrimary } ?? roots.first
            guard let activeMount = mount else { return }
            let base = account.baseUrl.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
            var comps = URLComponents(string: "\(base)/api/v2/mounts/\(activeMount.mountId)/files/remove")
            comps?.queryItems = [URLQueryItem(name: "path", value: node.path)]
            guard let url = comps?.url else { return }
            var req = URLRequest(url: url)
            req.httpMethod = "DELETE"
            req.setValue(basicAuthHeader(user: account.username, pass: account.secret), forHTTPHeaderField: "Authorization")
            _ = try await session.data(for: req)

        case .webdav:
            let base = account.baseUrl.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
            guard let url = URL(string: base + node.path) else { return }
            var req = URLRequest(url: url)
            req.httpMethod = "DELETE"
            req.setValue(basicAuthHeader(user: account.username, pass: account.secret), forHTTPHeaderField: "Authorization")
            _ = try await session.data(for: req)

        case .googleDrive:
            guard let url = URL(string: "https://www.googleapis.com/drive/v3/files/\(node.remoteId)") else { return }
            var req = URLRequest(url: url)
            req.httpMethod = "DELETE"
            req.setValue("Bearer \(account.secret)", forHTTPHeaderField: "Authorization")
            _ = try await session.data(for: req)

        case .oneDrive:
            guard let url = URL(string: "https://graph.microsoft.com/v1.0/me/drive/items/\(node.remoteId)") else { return }
            var req = URLRequest(url: url)
            req.httpMethod = "DELETE"
            req.setValue("Bearer \(account.secret)", forHTTPHeaderField: "Authorization")
            _ = try await session.data(for: req)

        case .ftp, .ftps, .sftp:
            break
        }
    }

    func buildDownloadRequest(account: CloudAccount, node: FileNode) throws -> URLRequest {
        switch account.type {
        case .koofr:
            let base = account.baseUrl.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
            var comps = URLComponents(string: "\(base)/content/api/v2/mounts/primary/files/get")
            comps?.queryItems = [URLQueryItem(name: "path", value: node.path)]
            guard let url = comps?.url else { throw URLError(.badURL) }
            var req = URLRequest(url: url)
            req.setValue(basicAuthHeader(user: account.username, pass: account.secret), forHTTPHeaderField: "Authorization")
            return req

        case .webdav:
            let base = account.baseUrl.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
            guard let url = URL(string: base + node.path) else { throw URLError(.badURL) }
            var req = URLRequest(url: url)
            req.setValue(basicAuthHeader(user: account.username, pass: account.secret), forHTTPHeaderField: "Authorization")
            return req

        case .googleDrive:
            guard let url = URL(string: "https://www.googleapis.com/drive/v3/files/\(node.remoteId)?alt=media") else { throw URLError(.badURL) }
            var req = URLRequest(url: url)
            req.setValue("Bearer \(account.secret)", forHTTPHeaderField: "Authorization")
            return req

        case .oneDrive:
            guard let url = URL(string: "https://graph.microsoft.com/v1.0/me/drive/items/\(node.remoteId)/content") else { throw URLError(.badURL) }
            var req = URLRequest(url: url)
            req.setValue("Bearer \(account.secret)", forHTTPHeaderField: "Authorization")
            return req

        case .ftp, .ftps, .sftp:
            throw URLError(.unsupportedURL)
        }
    }

    func basicAuthHeader(user: String, pass: String) -> String {
        let token = Data("\(user):\(pass)".utf8).base64EncodedString()
        return "Basic \(token)"
    }
}
