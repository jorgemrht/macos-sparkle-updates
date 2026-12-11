import Foundation
import Observation
import UserNotifications

/// The app's notifications: a reminder when a pin is due.
@Observable
final class Notifier: NSObject {
    /// The user's switch in Settings for reminder notifications.
    var remindersEnabled = UserDefaults.standard.object(forKey: "RemindersEnabled") as? Bool ?? true {
        didSet { UserDefaults.standard.set(remindersEnabled, forKey: "RemindersEnabled") }
    }

    override init() {
        super.init()
        UNUserNotificationCenter.current().delegate = self
    }

    func requestPermission() async {
        _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])
    }

    func remind(about title: String, in seconds: TimeInterval) async {
        guard remindersEnabled else { return }
        let content = UNMutableNotificationContent()
        content.title = String(localized: "Pin reminder")
        content.body = title
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: max(seconds, 1), repeats: false)
        try? await UNUserNotificationCenter.current().add(
            UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: trigger))
    }
}

extension Notifier: UNUserNotificationCenterDelegate {
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter,
                                            willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner]
    }
}
