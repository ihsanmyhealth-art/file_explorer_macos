import SwiftUI

struct DesktopHubView: View {
    @EnvironmentObject var store: HubStore
    @Environment(\.colorScheme) var colorScheme
    @State private var showNewFolderAlert = false
    @State private var newFolderName = ""
    @State private var renamingNode: FileNode? = nil
    @State private var renameText = ""

    var palette: FinderPalette {
        FinderPalette.resolve(colorScheme: colorScheme, accentStyle: store.config.accentStyle)
    }

    var body: some View {
        NavigationSplitView {
            SidebarView(palette: palette)
                .navigationSplitViewColumnWidth(min: 210, ideal: 240, max: 300)
        } detail: {
            VStack(spacing: 0) {
                if let banner = store.statusBanner {
                    HStack {
                        Image(systemName: "info.circle.fill")
                        Text(banner).font(.caption)
                        Spacer()
                        Button("Dismiss") { store.statusBanner = nil }
                            .buttonStyle(.borderless)
                            .font(.caption)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(palette.selectionSoftBg)
                }

                switch store.selectedSection {
                case .home:
                    HomeOverviewView(palette: palette)
                case .files:
                    FilesExplorerView(
                        palette: palette,
                        onNewFolder: { showNewFolderAlert = true },
                        onRename: { node in
                            renamingNode = node
                            renameText = node.name
                        }
                    )
                case .photos:
                    PhotoHubView(palette: palette)
                case .pinned:
                    PinnedFavoritesView(palette: palette)
                case .tools:
                    ToolsDashboardView(palette: palette)
                }
            }
            .background(palette.canvasBg)
        }
        .preferredColorScheme(preferredScheme)
        .sheet(isPresented: $store.showPrintSheet) {
            PrintToolSheetView(fileUrl: store.activePrintFileUrl, palette: palette)
                .frame(minWidth: 920, minHeight: 680)
        }
        .sheet(isPresented: $store.showAccountSheet) {
            CloudAccountsSheet(palette: palette)
                .frame(minWidth: 560, minHeight: 460)
        }
        .sheet(isPresented: $store.showSettingsSheet) {
            HubSettingsSheet(palette: palette)
                .frame(minWidth: 520, minHeight: 440)
        }
        .sheet(isPresented: $store.showAnalyzerSheet) {
            StorageAnalyzerSheet(palette: palette)
                .frame(minWidth: 680, minHeight: 520)
        }
        .sheet(isPresented: $store.showRecycleBinSheet) {
            RecycleBinSheet(palette: palette)
                .frame(minWidth: 560, minHeight: 420)
        }
        .sheet(item: $store.inspectedNode) { node in
            NodePropertiesSheet(node: node, palette: palette)
                .frame(minWidth: 440, minHeight: 340)
        }
        .alert("New Folder", isPresented: $showNewFolderAlert) {
            TextField("Folder name", text: $newFolderName)
            Button("Create") {
                let name = newFolderName.trimmingCharacters(in: .whitespacesAndNewlines)
                newFolderName = ""
                if !name.isEmpty {
                    Task { await store.createNewFolder(name: name) }
                }
            }
            Button("Cancel", role: .cancel) { newFolderName = "" }
        }
        .alert("Rename Item", isPresented: Binding(get: { renamingNode != nil }, set: { if !$0 { renamingNode = nil } })) {
            TextField("New name", text: $renameText)
            Button("Rename") {
                if let node = renamingNode, !renameText.isEmpty {
                    Task { await store.renameNode(node, newName: renameText) }
                }
                renamingNode = nil
            }
            Button("Cancel", role: .cancel) { renamingNode = nil }
        }
    }

    private var preferredScheme: ColorScheme? {
        switch store.config.themeMode {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }
}

private struct SidebarView: View {
    @EnvironmentObject var store: HubStore
    let palette: FinderPalette

    var body: some View {
        List {
            Section("Workspace") {
                ForEach(HubSection.allCases) { section in
                    Button {
                        store.selectedSection = section
                    } label: {
                        Label(section.rawValue, systemImage: section.symbolName)
                            .foregroundColor(store.selectedSection == section ? palette.accent : palette.textPrimary)
                    }
                    .buttonStyle(.plain)
                }
            }

            Section("Mac Locations") {
                sidebarLocation("Downloads", icon: "arrow.down.circle", path: LocalRepository.shared.downloadsDirectory.path)
                sidebarLocation("Documents", icon: "doc", path: LocalRepository.shared.documentsDirectory.path)
                sidebarLocation("Desktop", icon: "menubar.dock.rectangle", path: LocalRepository.shared.desktopDirectory.path)
                sidebarLocation("Staging (/Temp)", icon: "tray.and.arrow.down", path: LocalRepository.shared.stagingDirectory.path)
            }

            Section("Clouds & Mounts") {
                if store.accounts.isEmpty {
                    Button("Add Cloud Account…") { store.showAccountSheet = true }
                        .font(.caption)
                } else {
                    ForEach(store.accounts) { acc in
                        Button {
                            Task {
                                let loc = LocationRef(
                                    source: .remote,
                                    accountId: acc.id,
                                    path: acc.type == .koofr ? "__mounts__" : (acc.usesItemIds ? "root" : "/")
                                )
                                await store.navigate(to: loc)
                            }
                        } label: {
                            Label(acc.label, systemImage: "cloud.fill")
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            Section("Library") {
                ForEach(LibraryCategory.allCases) { cat in
                    Button {
                        Task {
                            await store.navigate(to: LocationRef(source: .category, category: cat))
                        }
                    } label: {
                        Label(cat.label, systemImage: cat.symbolName)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .listStyle(.sidebar)
    }

    private func sidebarLocation(_ title: String, icon: String, path: String) -> some View {
        Button {
            Task { await store.navigate(to: LocationRef(source: .local, path: path)) }
        } label: {
            Label(title, systemImage: icon)
        }
        .buttonStyle(.plain)
    }
}

private struct HomeOverviewView: View {
    @EnvironmentObject var store: HubStore
    let palette: FinderPalette

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Koofr Hub macOS")
                            .font(.largeTitle.bold())
                        Text("Unified Cloud & Local Finder · Staging · Print Preprocessor · EXIF Map")
                            .foregroundColor(palette.textSecondary)
                    }
                    Spacer()
                    Button {
                        store.showAccountSheet = true
                    } label: {
                        Label("Manage Clouds", systemImage: "cloud.fill")
                    }
                    .buttonStyle(.borderedProminent)
                }

                // Quick Cloud Cards
                Text("Connected Clouds & Mounts").font(.headline)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 210), spacing: 12)], spacing: 12) {
                    ForEach(store.remoteRoots) { root in
                        Button {
                            Task {
                                await store.navigate(to: LocationRef(
                                    source: .remote,
                                    accountId: root.accountId,
                                    mountName: root.mountName,
                                    path: root.rootPathOrId
                                ))
                            }
                        } label: {
                            HStack(spacing: 12) {
                                Image(systemName: "externaldrive.connected.to.line.below.fill")
                                    .font(.title2)
                                    .foregroundColor(palette.accent)
                                VStack(alignment: .leading) {
                                    Text(root.mountName).font(.headline).lineLimit(1)
                                    Text(root.kind.rawValue).font(.caption).foregroundColor(palette.textSecondary)
                                }
                                Spacer()
                            }
                            .padding(14)
                            .background(palette.sidebarBg)
                            .cornerRadius(12)
                        }
                        .buttonStyle(.plain)
                    }
                }

                // Quick Tools
                Text("Quick Actions").font(.headline)
                HStack(spacing: 12) {
                    quickCard("Print Preprocessor", subtitle: "DOCX / XLSX / PPTX / PDF", icon: "printer.fill") {
                        store.activePrintFileUrl = nil
                        store.showPrintSheet = true
                    }
                    quickCard("Staging Folder", subtitle: "Local /Temp sync buffer", icon: "tray.full.fill") {
                        Task { await store.navigate(to: LocationRef(source: .local, path: LocalRepository.shared.stagingDirectory.path)) }
                    }
                    quickCard("Storage Analyzer", subtitle: "Duplicates & top 50 files", icon: "chart.pie.fill") {
                        store.runStorageAnalysis()
                        store.showAnalyzerSheet = true
                    }
                    quickCard("Photo Map", subtitle: "GPS EXIF pins", icon: "map.fill") {
                        store.photoSubTab = .map
                        store.selectedSection = .photos
                    }
                }
            }
            .padding(24)
        }
    }

    private func quickCard(_ title: String, subtitle: String, icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 6) {
                Image(systemName: icon).font(.title2).foregroundColor(palette.accent)
                Text(title).font(.headline)
                Text(subtitle).font(.caption).foregroundColor(palette.textSecondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(14)
            .background(palette.sidebarBg)
            .cornerRadius(12)
        }
        .buttonStyle(.plain)
    }
}

private struct FilesExplorerView: View {
    @EnvironmentObject var store: HubStore
    let palette: FinderPalette
    let onNewFolder: () -> Void
    let onRename: (FileNode) -> Void

    var body: some View {
        VStack(spacing: 0) {
            // Top Explorer Toolbar
            HStack(spacing: 10) {
                Button {
                    Task { await store.navigateBack() }
                } label: {
                    Image(systemName: "chevron.left")
                }
                .disabled(store.navigationHistory.isEmpty)

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 4) {
                        ForEach(store.breadcrumbs()) { seg in
                            Button(seg.label) {
                                Task { await store.navigate(to: seg.location) }
                            }
                            .buttonStyle(.borderless)
                            Text("/").foregroundColor(palette.textSecondary)
                        }
                    }
                }

                Spacer()

                TextField("Search…", text: $store.searchQuery)
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 180)
                    .onSubmit { Task { await store.refreshCurrentLocation() } }

                Picker("View", selection: Binding(
                    get: { store.config.viewMode },
                    set: { mode in store.updateConfig { $0.viewMode = mode } }
                )) {
                    ForEach(HubViewMode.allCases) { mode in
                        Text(mode.rawValue).tag(mode)
                    }
                }
                .pickerStyle(.segmented)
                .frame(width: 110)

                if store.currentLocation.source == .local {
                    Button(action: onNewFolder) {
                        Image(systemName: "folder.badge.plus")
                    }
                    .help("New Folder")
                }

                if store.clipboard != nil && store.currentLocation.source == .local {
                    Button("Paste") {
                        Task { await store.pasteClipboard() }
                    }
                }

                Button {
                    Task { await store.refreshCurrentLocation() }
                } label: {
                    Image(systemName: "arrow.clockwise")
                }
            }
            .padding(10)
            .background(palette.toolbarBg)

            // File Type Filter Bar
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(FileTypeFilter.allCases) { filter in
                        Button(filter.rawValue) {
                            store.fileTypeFilter = filter
                            Task { await store.refreshCurrentLocation() }
                        }
                        .buttonStyle(.bordered)
                        .tint(store.fileTypeFilter == filter ? palette.accent : .secondary)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
            }

            Divider()

            if store.isLoading {
                Spacer()
                ProgressView("Loading…")
                Spacer()
            } else if store.nodes.isEmpty {
                Spacer()
                Text("Folder is empty").foregroundColor(palette.textSecondary)
                Spacer()
            } else if store.config.viewMode == .list {
                List(store.nodes) { node in
                    FileRowView(node: node, palette: palette, onRename: onRename)
                        .onTapGesture(count: 2) {
                            Task { await store.openNode(node) }
                        }
                }
                .listStyle(.inset)
            } else {
                ScrollView {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 130), spacing: 14)], spacing: 14) {
                        ForEach(store.nodes) { node in
                            VStack(spacing: 6) {
                                Image(systemName: node.symbolName)
                                    .font(.system(size: 34))
                                    .foregroundColor(node.isDir ? palette.folderBlue : palette.accent)
                                Text(node.name)
                                    .font(.caption)
                                    .lineLimit(2)
                                    .multilineTextAlignment(.center)
                            }
                            .padding(10)
                            .frame(maxWidth: .infinity)
                            .background(palette.sidebarBg)
                            .cornerRadius(10)
                            .onTapGesture(count: 2) {
                                Task { await store.openNode(node) }
                            }
                            .contextMenu {
                                nodeContextMenu(node: node, onRename: onRename)
                            }
                        }
                    }
                    .padding(16)
                }
            }
        }
    }

    @ViewBuilder
    private func nodeContextMenu(node: FileNode, onRename: @escaping (FileNode) -> Void) -> some View {
        Button("Open") { Task { await store.openNode(node) } }
        if !node.isDir && node.isOfficeDoc {
            Button("Open in Microsoft Web App") { ActionRouter.shared.openMicrosoftWebApp(for: node) }
        }
        if !node.isDir && node.isGeminiFriendly {
            Button("Open Gemini Web") { ActionRouter.shared.openGeminiWeb() }
        }
        if !node.isDir && node.isPrintable {
            Button("Print Preprocessor") { Task { await store.openInPrintTool(node) } }
        }
        Divider()
        if node.source == .remote {
            Button("Stage to Local /Temp") { Task { await store.stageRemoteNode(node) } }
        } else {
            Button("Upload to Default Cloud") { Task { await store.uploadLocalNodeToDefaultCloud(node) } }
            Button("Reveal in Finder") { ActionRouter.shared.revealInFinder(localPath: node.path) }
            Button("Compress to ZIP") { Task { await store.compressNode(node) } }
            if node.isZipArchive {
                Button("Extract ZIP") { Task { await store.extractNode(node) } }
            }
        }
        Divider()
        Button(store.isPinned(node) ? "Unpin" : "Pin to Favorites") { store.togglePin(for: node) }
        Button("Properties & SHA-256") { store.inspectedNode = node }
        if node.source != .remote {
            Button("Copy") { store.clipboard = ClipboardState(op: .copy, items: [node]) }
            Button("Cut") { store.clipboard = ClipboardState(op: .cut, items: [node]) }
            Button("Rename") { onRename(node) }
        }
        Button("Delete", role: .destructive) { Task { await store.deleteNode(node) } }
    }
}

private struct FileRowView: View {
    @EnvironmentObject var store: HubStore
    let node: FileNode
    let palette: FinderPalette
    let onRename: (FileNode) -> Void

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: node.symbolName)
                .font(.title3)
                .foregroundColor(node.isDir ? palette.folderBlue : palette.accent)
                .frame(width: 24)

            VStack(alignment: .leading, spacing: 2) {
                Text(node.name).font(.body).lineLimit(1)
                Text("\(node.kindLabel) · \(node.isDir ? "Folder" : Formatters.bytes(node.sizeBytes))")
                    .font(.caption)
                    .foregroundColor(palette.textSecondary)
            }

            Spacer()

            Text(Formatters.date(node.lastModifiedMs))
                .font(.caption)
                .foregroundColor(palette.textSecondary)

            Menu {
                Button("Open") { Task { await store.openNode(node) } }
                if !node.isDir && node.isPrintable {
                    Button("Print Preprocessor") { Task { await store.openInPrintTool(node) } }
                }
                if !node.isDir && node.isOfficeDoc {
                    Button("Microsoft Web App") { ActionRouter.shared.openMicrosoftWebApp(for: node) }
                }
                if node.source == .remote {
                    Button("Stage to /Temp") { Task { await store.stageRemoteNode(node) } }
                } else {
                    Button("Upload to Cloud") { Task { await store.uploadLocalNodeToDefaultCloud(node) } }
                    Button("Compress ZIP") { Task { await store.compressNode(node) } }
                    if node.isZipArchive {
                        Button("Extract ZIP") { Task { await store.extractNode(node) } }
                    }
                }
                Button(store.isPinned(node) ? "Unpin" : "Pin") { store.togglePin(for: node) }
                Button("Properties") { store.inspectedNode = node }
                if node.source != .remote {
                    Button("Copy") { store.clipboard = ClipboardState(op: .copy, items: [node]) }
                    Button("Cut") { store.clipboard = ClipboardState(op: .cut, items: [node]) }
                    Button("Rename") { onRename(node) }
                }
                Button("Delete", role: .destructive) { Task { await store.deleteNode(node) } }
            } label: {
                Image(systemName: "ellipsis.circle")
            }
            .menuStyle(.borderlessButton)
            .frame(width: 28)
        }
        .padding(.vertical, 3)
    }
}

private struct PinnedFavoritesView: View {
    @EnvironmentObject var store: HubStore
    let palette: FinderPalette

    var body: some View {
        List {
            if store.pinnedItems.isEmpty {
                Text("No pinned favorites yet. Pin any folder or file from the Files tab.")
                    .foregroundColor(palette.textSecondary)
            } else {
                ForEach(store.pinnedItems) { pin in
                    HStack {
                        Image(systemName: pin.isDir ? "folder.fill" : "doc.fill")
                            .foregroundColor(palette.folderBlue)
                        VStack(alignment: .leading) {
                            Text(pin.label).font(.headline)
                            Text(pin.path).font(.caption).foregroundColor(palette.textSecondary)
                        }
                        Spacer()
                        Button("Open") {
                            Task { await store.navigate(to: pin.toLocationRef()) }
                        }
                        Button(role: .destructive) {
                            store.pinnedItems.removeAll { $0.id == pin.id }
                            KeychainStore.shared.savePins(store.pinnedItems)
                        } label: {
                            Image(systemName: "trash")
                        }
                    }
                }
            }
        }
    }
}

private struct ToolsDashboardView: View {
    @EnvironmentObject var store: HubStore
    let palette: FinderPalette

    var body: some View {
        List {
            if !store.pendingEdits.isEmpty {
                Section("Pending Cloud Sync (\(store.pendingEdits.count))") {
                    ForEach(store.pendingEdits) { edit in
                        HStack {
                            VStack(alignment: .leading) {
                                Text(edit.displayName).font(.headline)
                                Text("\(edit.mountName)\(edit.remotePath)").font(.caption).foregroundColor(palette.textSecondary)
                            }
                            Spacer()
                            Button("Push Changes") {
                                Task { await store.syncPendingEdit(edit) }
                            }
                            .buttonStyle(.borderedProminent)
                            Button("Discard") {
                                store.dismissPendingEdit(edit)
                            }
                        }
                    }
                }
            }

            Section("Utilities") {
                toolRow("Print Preprocessor (In-App)", subtitle: "Edit & print PDF, DOCX, PPTX, XLSX, and images", icon: "printer.fill") {
                    store.activePrintFileUrl = nil
                    store.showPrintSheet = true
                }
                if !store.config.printPortalUrl.isEmpty {
                    toolRow("Hosted Print URL", subtitle: store.config.printPortalUrl, icon: "safari.fill") {
                        ActionRouter.shared.openExternalUrl(store.config.printPortalUrl)
                    }
                }
                toolRow("Gemini Web", subtitle: "Open Gemini in default browser", icon: "sparkles") {
                    ActionRouter.shared.openGeminiWeb()
                }
                toolRow("Storage Analyzer & Duplicates", subtitle: "Category sizes, top 50 largest & SHA-256 duplicates", icon: "chart.bar.xaxis") {
                    store.runStorageAnalysis()
                    store.showAnalyzerSheet = true
                }
                toolRow("Recycle Bin (\(store.trashEntries.count))", subtitle: "Restore or permanently purge deleted local files", icon: "trash.fill") {
                    store.showRecycleBinSheet = true
                }
                toolRow("Cloud Accounts (\(store.accounts.count))", subtitle: "Configure Koofr, WebDAV, Google Drive, OneDrive", icon: "cloud.fill") {
                    store.showAccountSheet = true
                }
                toolRow("Settings", subtitle: "Theme, accent color, recycle bin, default cloud mount", icon: "gearshape.fill") {
                    store.showSettingsSheet = true
                }
            }
        }
    }

    private func toolRow(_ title: String, subtitle: String, icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 14) {
                Image(systemName: icon).font(.title2).foregroundColor(palette.accent).frame(width: 28)
                VStack(alignment: .leading) {
                    Text(title).font(.headline)
                    Text(subtitle).font(.caption).foregroundColor(palette.textSecondary)
                }
                Spacer()
                Image(systemName: "chevron.right").foregroundColor(palette.textSecondary)
            }
            .padding(.vertical, 4)
        }
        .buttonStyle(.plain)
    }
}
