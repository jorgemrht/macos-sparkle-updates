import SwiftUI

struct SettingsView: View {
    @Bindable var history: ClipboardHistory

    var body: some View {
        Form {
            Stepper("Keep \(history.limit) items", value: $history.limit, in: 5...100)
        }
        .padding()
        .frame(width: 320)
    }
}
