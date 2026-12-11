import SwiftUI

@main
struct ClipStashApp: App {
    @State private var history = ClipboardHistory()

    var body: some Scene {
        MenuBarExtra("ClipStash", systemImage: "doc.on.clipboard") {
            ForEach(history.items) { item in
                Button(item.preview) { history.copy(item) }
            }
            if history.items.isEmpty {
                Text("Nothing copied yet")
            }
            Divider()
            SettingsLink { Text("Settings…") }
                .keyboardShortcut(",")
            Button("Quit ClipStash") { NSApplication.shared.terminate(nil) }
                .keyboardShortcut("q")
        }

        Settings {
            SettingsView(history: history)
        }
    }
}
