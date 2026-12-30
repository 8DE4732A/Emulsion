import SwiftUI

@main
struct EmulsionApp: App {
    init() {
        RenderCLI.runIfRequested()
    }

    var body: some Scene {
        WindowGroup {
            EditorView()
                .frame(minWidth: 1120, minHeight: 720)
        }
        .windowStyle(.titleBar)
        .commands {
            CommandGroup(replacing: .newItem) {}
        }
    }
}
