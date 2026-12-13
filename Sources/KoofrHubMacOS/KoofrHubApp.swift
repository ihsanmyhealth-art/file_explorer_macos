import SwiftUI

@main
struct KoofrHubApp: App {
    @StateObject private var store = HubStore()

    var body: some Scene {
        WindowGroup("Koofr Hub") {
            DesktopHubView()
                .environmentObject(store)
                .frame(minWidth: 980, minHeight: 640)
                .task {
                    await store.bootstrap()
                }
        }
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("Open Print Preprocessor") {
                    store.activePrintFileUrl = nil
                    store.showPrintSheet = true
                }
                .keyboardShortcut("p", modifiers: [.command, .shift])

                Button("Manage Cloud Accounts") {
                    store.showAccountSheet = true
                }
                .keyboardShortcut(",", modifiers: [.command, .option])
            }
        }
    }
}
