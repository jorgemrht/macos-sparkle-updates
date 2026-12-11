import SwiftUI

struct SettingsView: View {
    @Bindable var notifier: Notifier

    var body: some View {
        Form {
            Toggle("Pin reminder notifications", isOn: $notifier.remindersEnabled)
        }
        .formStyle(.grouped)
        .frame(width: 380)
    }
}
