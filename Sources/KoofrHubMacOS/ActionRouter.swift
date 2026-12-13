import Foundation
import AppKit

@MainActor
final class ActionRouter {
    static let shared = ActionRouter()
    private init() {}

    func openWithDefaultApp(localPath: String) {
        NSWorkspace.shared.open(URL(fileURLWithPath: localPath))
    }

    func revealInFinder(localPath: String) {
        NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: localPath)])
    }

    func openExternalUrl(_ urlString: String) {
        guard let url = URL(string: urlString) else { return }
        NSWorkspace.shared.open(url)
    }

    func openMicrosoftWebApp(for node: FileNode) {
        if !node.webUrl.isEmpty {
            openExternalUrl(node.webUrl)
            return
        }
        let target: String = {
            switch node.fileExtension {
            case "doc", "docx", "rtf", "odt": return "https://www.office.com/launch/word"
            case "xls", "xlsx", "csv", "ods": return "https://www.office.com/launch/excel"
            case "ppt", "pptx", "odp": return "https://www.office.com/launch/powerpoint"
            default: return "https://www.office.com"
            }
        }()
        openExternalUrl(target)
    }

    func openGeminiWeb() {
        openExternalUrl("https://gemini.google.com/app")
    }

    func shareItems(urls: [URL], from view: NSView?) {
        let picker = NSSharingServicePicker(items: urls)
        if let v = view {
            picker.show(relativeTo: v.bounds, of: v, preferredEdge: .minY)
        }
    }
}
