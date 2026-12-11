import SwiftUI

struct BoardView: View {
    @Bindable var store: PinStore
    let notifier: Notifier
    @State private var newTitle = ""

    var body: some View {
        List(store.pins) { pin in
            HStack {
                Text(pin.title)
                Spacer()
                Button("Remind Me") {
                    Task { await notifier.remind(about: pin.title, in: 3600) }
                }
            }
        }
        .toolbar {
            ToolbarItem {
                Button("Add Pin", systemImage: "plus") {
                    store.add(title: "New pin", url: URL(string: "https://www.apple.com")!)
                }
            }
        }
        .frame(minWidth: 420, minHeight: 300)
        .task { await notifier.requestPermission() }
    }
}
