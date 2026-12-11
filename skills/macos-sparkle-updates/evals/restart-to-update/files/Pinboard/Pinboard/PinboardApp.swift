import SwiftUI

@main
struct PinboardApp: App {
    @State private var store = PinStore()
    @State private var notifier = Notifier()

    var body: some Scene {
        Window("Pinboard", id: "board") {
            BoardView(store: store, notifier: notifier)
                .onAppear { NSApp.setActivationPolicy(.regular) }
                .onDisappear { NSApp.setActivationPolicy(.accessory) }
        }

        MenuBarExtra("Pinboard", systemImage: "pin") {
            ForEach(store.pins.prefix(5)) { pin in
                Button(pin.title) { store.open(pin) }
            }
            Divider()
            OpenBoardButton()
            SettingsLink { Text("Settings…") }
            Divider()
            Button("Quit Pinboard") { NSApplication.shared.terminate(nil) }
                .keyboardShortcut("q")
        }

        Settings {
            SettingsView(notifier: notifier)
        }
    }
}

struct OpenBoardButton: View {
    @Environment(\.openWindow) private var openWindow
    var body: some View {
        Button("Open Pinboard") {
            openWindow(id: "board")
            NSApp.activate()
        }
    }
}
