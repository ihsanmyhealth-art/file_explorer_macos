import SwiftUI
import WebKit

struct PrintToolSheetView: View {
    @Environment(\.dismiss) var dismiss
    let fileUrl: URL?
    let palette: FinderPalette

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Print Preprocessor").font(.headline)
                if let url = fileUrl {
                    Text("· \(url.lastPathComponent)").foregroundColor(palette.textSecondary)
                }
                Spacer()
                if let url = fileUrl {
                    Button("Open in System Preview") {
                        ActionRouter.shared.openWithDefaultApp(localPath: url.path)
                    }
                }
                Button("Close") { dismiss() }
            }
            .padding(12)
            .background(palette.toolbarBg)

            Divider()

            PrintWebView(fileUrl: fileUrl)
        }
    }
}

struct PrintWebView: NSViewRepresentable {
    let fileUrl: URL?

    func makeNSView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.preferences.setValue(true, forKey: "allowFileAccessFromFileURLs")
        let webView = WKWebView(frame: .zero, configuration: config)
        if let htmlUrl = Bundle.module.url(forResource: "print_tool", withExtension: "html") {
            webView.loadFileURL(htmlUrl, allowingReadAccessTo: htmlUrl.deletingLastPathComponent())
        } else {
            let fallbackHtml = """
            <!doctype html>
            <html><body style="font-family:-apple-system;padding:24px;">
            <h2>Koofr Hub Print Preprocessor</h2>
            <p>Drop or select a PDF, DOCX, XLSX, PPTX, or image to format and print.</p>
            <input type="file" onchange="window.print()" />
            <button onclick="window.print()">Print Page</button>
            </body></html>
            """
            webView.loadHTMLString(fallbackHtml, baseURL: nil)
        }
        return webView
    }

    func updateNSView(_ nsView: WKWebView, context: Context) {}
}

struct CloudAccountsSheet: View {
    @EnvironmentObject var store: HubStore
    @Environment(\.dismiss) var dismiss
    let palette: FinderPalette

    @State private var draft = CloudAccount()

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("Cloud Accounts").font(.title3.bold())
                Spacer()
                Button("Close") { dismiss() }
            }
            Divider()

            List {
                ForEach(store.accounts) { acc in
                    HStack {
                        VStack(alignment: .leading) {
                            Text(acc.label).font(.headline)
                            Text("\(acc.type.label) · \(acc.username.isEmpty ? acc.baseUrl : acc.username)")
                                .font(.caption)
                                .foregroundColor(palette.textSecondary)
                        }
                        Spacer()
                        Button(role: .destructive) {
                            store.deleteAccount(acc)
                        } label: {
                            Image(systemName: "trash")
                        }
                    }
                }
            }
            .frame(height: 150)

            Text("Add / Update Account").font(.headline)
            Form {
                Picker("Provider", selection: $draft.type) {
                    ForEach(CloudAccountType.allCases) { t in
                        Text(t.label).tag(t)
                    }
                }
                TextField("Display Name", text: $draft.displayName)
                TextField("Base URL", text: $draft.baseUrl)
                TextField("Username / Email", text: $draft.username)
                SecureField("App Password / OAuth Access Token", text: $draft.secret)
            }

            HStack {
                Spacer()
                Button("Save Account to Keychain") {
                    store.saveAccount(draft)
                    draft = CloudAccount()
                }
                .buttonStyle(.borderedProminent)
            }
        }
        .padding(20)
    }
}

struct HubSettingsSheet: View {
    @EnvironmentObject var store: HubStore
    @Environment(\.dismiss) var dismiss
    let palette: FinderPalette

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("Hub Settings").font(.title3.bold())
                Spacer()
                Button("Done") { dismiss() }
            }
            Divider()
            Form {
                Picker("Theme", selection: Binding(
                    get: { store.config.themeMode },
                    set: { v in store.updateConfig { $0.themeMode = v } }
                )) {
                    ForEach(ThemeMode.allCases) { m in Text(m.rawValue).tag(m) }
                }

                Picker("Accent", selection: Binding(
                    get: { store.config.accentStyle },
                    set: { v in store.updateConfig { $0.accentStyle = v } }
                )) {
                    ForEach(AccentStyle.allCases) { a in Text(a.rawValue).tag(a) }
                }

                Picker("Print Mode", selection: Binding(
                    get: { store.config.printMode },
                    set: { v in store.updateConfig { $0.printMode = v } }
                )) {
                    ForEach(PrintMode.allCases) { p in Text(p.rawValue).tag(p) }
                }

                TextField("Hosted Print Portal URL", text: Binding(
                    get: { store.config.printPortalUrl },
                    set: { v in store.updateConfig { $0.printPortalUrl = v } }
                ))

                Toggle("Use Recycle Bin on Local Delete", isOn: Binding(
                    get: { store.config.useRecycleBin },
                    set: { v in store.updateConfig { $0.useRecycleBin = v } }
                ))

                Toggle("Show Hidden Files (.*)", isOn: Binding(
                    get: { store.config.showHiddenFiles },
                    set: { v in store.updateConfig { $0.showHiddenFiles = v } }
                ))
            }
            Spacer()
        }
        .padding(20)
    }
}

struct StorageAnalyzerSheet: View {
    @EnvironmentObject var store: HubStore
    @Environment(\.dismiss) var dismiss
    let palette: FinderPalette

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("Storage Analyzer & SHA-256 Duplicates").font(.title3.bold())
                Spacer()
                Button("Rescan") { store.runStorageAnalysis() }
                Button("Close") { dismiss() }
            }
            Divider()

            if let report = store.storageReport {
                HStack(spacing: 24) {
                    LabeledContent("Total Disk", value: Formatters.bytes(report.totalBytes))
                    LabeledContent("Used", value: Formatters.bytes(report.usedBytes))
                    LabeledContent("Free", value: Formatters.bytes(report.freeBytes))
                    LabeledContent("Scanned", value: "\(report.scannedCount) files")
                }

                List {
                    Section("Categories") {
                        ForEach(report.categories) { cat in
                            HStack {
                                Text(cat.category.label)
                                Spacer()
                                Text("\(cat.count) files · \(Formatters.bytes(cat.bytes))")
                                    .foregroundColor(palette.textSecondary)
                            }
                        }
                    }

                    Section("Duplicate Groups (\(report.duplicateGroups.count))") {
                        ForEach(report.duplicateGroups) { group in
                            VStack(alignment: .leading) {
                                Text("SHA-256: \(group.hashShort)… · \(Formatters.bytes(group.sizeEach)) each")
                                    .font(.headline)
                                ForEach(group.files) { f in
                                    Text(f.path).font(.caption).foregroundColor(palette.textSecondary)
                                }
                            }
                        }
                    }
                }
            } else {
                ProgressView("Analyzing storage…")
            }
        }
        .padding(20)
    }
}

struct RecycleBinSheet: View {
    @EnvironmentObject var store: HubStore
    @Environment(\.dismiss) var dismiss
    let palette: FinderPalette

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("Recycle Bin").font(.title3.bold())
                Spacer()
                Button("Empty Bin", role: .destructive) { store.emptyTrash() }
                    .disabled(store.trashEntries.isEmpty)
                Button("Close") { dismiss() }
            }
            Divider()
            List {
                ForEach(store.trashEntries) { entry in
                    HStack {
                        VStack(alignment: .leading) {
                            Text(entry.fileName).font(.headline)
                            Text("Original: \(entry.originalPath)").font(.caption).foregroundColor(palette.textSecondary)
                        }
                        Spacer()
                        Button("Restore") {
                            Task { await store.restoreTrash(entry) }
                        }
                    }
                }
            }
        }
        .padding(20)
    }
}

struct NodePropertiesSheet: View {
    @Environment(\.dismiss) var dismiss
    let node: FileNode
    let palette: FinderPalette

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Properties & Checksum").font(.title3.bold())
                Spacer()
                Button("Close") { dismiss() }
            }
            Divider()
            LabeledContent("Name", value: node.name)
            LabeledContent("Kind", value: node.kindLabel)
            LabeledContent("Size", value: Formatters.bytes(node.sizeBytes))
            LabeledContent("Modified", value: Formatters.date(node.lastModifiedMs))
            LabeledContent("Path", value: node.path)
            if node.source != .remote && !node.isDir {
                LabeledContent("SHA-256", value: LocalRepository.shared.sha256Hex(for: node.path))
            }
            Spacer()
        }
        .padding(20)
    }
}
