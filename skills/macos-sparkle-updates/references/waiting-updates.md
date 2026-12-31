# Waiting updates: reminders, notification, and "Restart to Update"

Read this for an app that has a status item, that has no Dock icon at least some of the time, or that offers "Restart to Update". An app always in the Dock, with no status item and no "Restart to Update", needs none of it: Sparkle shows its own alert when the person opens the app or comes back to it. Reminders in its windows are optional.

## Contents

- Where a waiting update appears
- Dock icon
- Notification
- The code
- An app that already uses notifications
- Downloading on its own and "Restart to Update"

## Where a waiting update appears

When a scheduled check finds an update that Sparkle does not show itself, the app shows a gentle reminder in its own UI. It never brings itself into the Dock, badges the Dock icon, or marks the status item: neither Sparkle nor Apple documents those for this.

| Place | For |
|---|---|
| "Update Available: VERSION…" in the status item's menu, above "Check for Updates…" | apps with a status item |
| An "Update Available" toolbar item | apps with windows, while one is open |
| One user notification per version | only while the app has no Dock icon, and only if the user said yes in step 2 |

All come from one `SPUStandardUserDriverDelegate`, which:

1. returns `true` from `supportsGentleScheduledUpdateReminders`;
2. returns `immediateFocus` from `standardUserDriverShouldHandleShowingScheduledUpdate(_:andInImmediateFocus:)`, so Sparkle shows its alert only when it would get focus and never behind other windows;
3. in `standardUserDriverWillHandleShowingUpdate(_:forUpdate:state:)`, sets the reminder only when `handleShowingUpdate` is `false`. Do not decide with `state.userInitiated`: Sparkle also shows scheduled checks in immediate focus, and the app would add a second reminder;
4. clears the reminder and the notification in `standardUserDriverDidReceiveUserAttention(forUpdate:)` and `standardUserDriverWillFinishUpdateSession()`.

Choosing any reminder calls `checkForUpdates()`, which shows Sparkle's window in focus (since 2.11 also from the status item of an app that is not active: add no `NSApp.activate`).

macOS hides menu bar extras when it runs out of room (Apple's HIG), and a notification may be off or not delivered (Sparkle): tell the user, and never rely on one of them alone.

## Dock icon

Sparkle reserves notifications for apps without a Dock icon. Step 1 recorded which kind of app this is:

- **Always in the Dock**: no notification, ever.
- **Never in the Dock**: the notification follows the rules below.
- **A Dock icon that comes and goes**: read `NSApp.activationPolicy()` when the update is found, and post only if it is not `.regular`. Where the app sets `.accessory`, it calls `appDidBecomeDockless()` right after, which posts the notification for an update that is still waiting; without that call only the menu shows it. Getting the Dock icon back withdraws nothing. The app keeps its own rule for its Dock icon: updates never change it.

## Notification

- One per update version. Store the version as notified only after the system accepted the notification (`UNUserNotificationCenter.add` returned without error), so that one found while notifications were off, or while the app had a Dock icon, is notified later.
- Withdraw it when the user attends to the update, and at launch once its version is installed: it outlives an app that was updated on quit or by hand. If the person opens one for a version already installed, bring the app forward and check nothing.
- Short title, no app name, a complete sentence (HIG), no badge.
- **The app has no notifications yet**: adding this one makes the app ask its users for permission, which step 2 has said. Set `allowsNotification = { true }`, `requestsNotificationPermission = true`, and the reminders as the notification center's delegate. Permission is requested where Sparkle's page does, in `updater(_:willScheduleUpdateCheckAfterDelay:)`.
- **The app already uses notifications**: go through them, as shown after the code.

## The code

Sparkle declares `SPUStandardUserDriverDelegate` without `@MainActor` but calls it on the main thread: use an isolated conformance (`@MainActor SPUStandardUserDriverDelegate`), which the compiler checks, not `@preconcurrency`.

```swift
import AppKit
import Sparkle
import UserNotifications

/// Shows a waiting scheduled update in the app's own UI: the status item's menu, the window toolbar,
/// and, when the app has no Dock icon, one user notification per version.
@Observable
final class UpdateReminders: NSObject {
    struct WaitingUpdate: Equatable {
        let displayVersion: String  // CFBundleShortVersionString of the update
        let version: String  // CFBundleVersion of the update (sparkle:version)
    }

    /// The update a scheduled check found and Sparkle did not show, until the user attends to it.
    private(set) var waiting: WaitingUpdate?
    /// An update Sparkle downloaded on its own and installs on quit; the app's menus offer it now.
    private(set) var readyToInstall: WaitingUpdate?
    @ObservationIgnored private var installNow: (() -> Void)?
    var availableVersion: String? { waiting?.displayVersion }
    /// Opens Sparkle's window: the model's `checkForUpdates()`.
    @ObservationIgnored var showUpdate: () -> Void = {}
    /// Opens the app's usual window: for a notification about a version that is already installed.
    @ObservationIgnored var showApp: () -> Void = { NSApp.activate() }
    /// Whether the app posts the update notification right now: `{ false }` (no notification), `{ true }`,
    /// or a read of the app's own switch for it.
    @ObservationIgnored var allowsNotification: () -> Bool = { false }
    /// Only when the app had no notifications and the user said yes in step 2.
    @ObservationIgnored var requestsNotificationPermission = false

    nonisolated static let notificationID = "UpdateAvailable"
    nonisolated static let versionKey = "version"
    private static let notifiedVersionKey = "UpdateRemindersNotifiedVersion"

    override init() {
        super.init()
        // A notification left by the version this one replaced.
        if let notified = UserDefaults.standard.string(forKey: Self.notifiedVersionKey), !Self.isNewer(notified) {
            withdrawNotification()
            UserDefaults.standard.removeObject(forKey: Self.notifiedVersionKey)
        }
    }

    /// Whether `version` (sparkle:version) is newer than the running app.
    private static func isNewer(_ version: String) -> Bool {
        guard let installed = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String else { return true }
        return SUStandardVersionComparator.default.compareVersion(installed, toVersion: version) == .orderedAscending
    }

    /// Call right after the app's own `setActivationPolicy(.accessory)`, if its Dock icon can go away while it runs.
    func appDidBecomeDockless() {
        guard let waiting else { return }
        notifyIfDockless(about: waiting)
    }

    /// Call from the app's existing notification delegate, if it has one.
    func openUpdate(version: String?) {
        if let version, !Self.isNewer(version) {
            showApp()  // Already installed: nothing to check.
        } else {
            showUpdate()
        }
    }

    /// Installs the downloaded update and relaunches the app (Sparkle's immediate installation block).
    /// Keep the block: if the person cancels quitting, choosing the item again must work.
    func restartToUpdate() {
        installNow?()
    }

    /// See "Restart to Update" below.
    func becameReadyToInstall(_ update: WaitingUpdate, install: @escaping () -> Void) {
        readyToInstall = update
        installNow = install
    }

    /// The update cycle ended without installing (an error): the block no longer does anything.
    func forgetReadyToInstall() {
        readyToInstall = nil
        installNow = nil
    }

    private func found(_ update: WaitingUpdate) {
        waiting = update
        notifyIfDockless(about: update)
    }

    private func notifyIfDockless(about update: WaitingUpdate) {
        // Sparkle: only dockless apps post notifications. Read now: the Dock icon may come and go while the app runs.
        guard NSApp.activationPolicy() != .regular, allowsNotification(),
              UserDefaults.standard.string(forKey: Self.notifiedVersionKey) != update.version
        else { return }
        Task { await post(update) }
    }

    private func post(_ update: WaitingUpdate) async {
        let center = UNUserNotificationCenter.current()
        let status = await center.notificationSettings().authorizationStatus
        guard status == .authorized || status == .provisional else { return }

        let content = UNMutableNotificationContent()
        content.title = String(localized: "Update available", comment: "Title of the notification for a new app version.")
        content.body = String(
            localized: "Version \(update.displayVersion) is ready to install.",
            comment: "Notification body; the variable is the new version, for example 2.1.")
        content.userInfo = [Self.versionKey: update.version]
        do {
            try await center.add(UNNotificationRequest(identifier: Self.notificationID, content: content, trigger: nil))
        } catch {
            return  // Not handed to the system: no marker, so the next time it is found may notify.
        }
        // Handed to the system: never again for this version.
        UserDefaults.standard.set(update.version, forKey: Self.notifiedVersionKey)
        if waiting != update {
            withdrawNotification()  // The user attended to the update while it was being posted.
        }
    }

    private func withdrawNotification() {
        let center = UNUserNotificationCenter.current()
        center.removeDeliveredNotifications(withIdentifiers: [Self.notificationID])
        center.removePendingNotificationRequests(withIdentifiers: [Self.notificationID])
    }

    private func clear() {
        waiting = nil
        withdrawNotification()
    }
}

extension UpdateReminders: @MainActor SPUStandardUserDriverDelegate {
    var supportsGentleScheduledUpdateReminders: Bool { true }

    func standardUserDriverShouldHandleShowingScheduledUpdate(
        _ update: SUAppcastItem, andInImmediateFocus immediateFocus: Bool
    ) -> Bool {
        immediateFocus  // Otherwise the app's reminders show it.
    }

    func standardUserDriverWillHandleShowingUpdate(
        _ handleShowingUpdate: Bool, forUpdate update: SUAppcastItem, state: SPUUserUpdateState
    ) {
        // Sparkle shows it itself (a user-initiated check, or a scheduled one in immediate focus): no reminder.
        guard !handleShowingUpdate else { return }
        found(WaitingUpdate(displayVersion: update.displayVersionString, version: update.versionString))
    }

    func standardUserDriverDidReceiveUserAttention(forUpdate update: SUAppcastItem) {
        clear()
    }

    func standardUserDriverWillFinishUpdateSession() {
        clear()
    }
}

extension UpdateReminders: SPUUpdaterDelegate {
    // Sparkle's suggested moment: the user has allowed automatic checks.
    func updater(_ updater: SPUUpdater, willScheduleUpdateCheckAfterDelay delay: TimeInterval) {
        guard requestsNotificationPermission else { return }
        Task { _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert]) }
    }
}

extension UpdateReminders: UNUserNotificationCenterDelegate {
    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse
    ) async {
        guard response.notification.request.identifier == Self.notificationID,
              response.actionIdentifier == UNNotificationDefaultActionIdentifier else { return }
        await openUpdate(version: response.notification.request.content.userInfo[Self.versionKey] as? String)
    }
}
```

An app with only a status item, or only windows, keeps that part. With the `@State` macro, give both properties their value only in `init`:

```swift
@main
struct MenuBarApp: App {
    @State private var reminders: UpdateReminders
    @State private var updater: AppUpdater

    init() {
        let reminders = UpdateReminders()
        let updater = AppUpdater(updaterDelegate: reminders, userDriverDelegate: reminders)
        reminders.showUpdate = { [weak updater] in updater?.checkForUpdates() }
        // Only for the update notification, in an app that had no notifications (this file imports UserNotifications):
        // reminders.allowsNotification = { true }
        // reminders.requestsNotificationPermission = true
        // UNUserNotificationCenter.current().delegate = reminders
        self.reminders = reminders
        self.updater = updater
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                .toolbar {
                    if reminders.availableVersion != nil {
                        ToolbarItem {
                            Button("Update Available") { updater.checkForUpdates() }
                        }
                    }
                }
        }
        .commands {
            CommandGroup(after: .appInfo) {
                UpdateCommand(updater: updater, reminders: reminders)
            }
        }
        MenuBarExtra("MyApp", systemImage: "app") {
            if let version = reminders.availableVersion {
                Button {
                    updater.checkForUpdates()
                } label: {
                    Text("Update Available: \(version)…",
                         comment: "Menu item for an update that has not been installed; the variable is its version.")
                }
                Divider()
            }
            UpdateCommand(updater: updater, reminders: reminders)
            Divider()
            Button("Quit MyApp") { NSApp.terminate(nil) }
        }
        Settings { UpdaterSettingsView(updater: updater) }
    }
}
```

## An app that already uses notifications

The app keeps its one notification delegate and its own permission. Never add a second delegate, prompt, or notification system: leave out the `UNUserNotificationCenterDelegate` extension of `UpdateReminders`, and keep `requestsNotificationPermission` off. The existing delegate only passes on the response to this notification:

```swift
import UserNotifications

/// The app's own notification helper. Only what concerns updates is new.
final class Notifier: NSObject {
    /// `@MainActor` in the type makes the closure `Sendable`: without it, Swift 6 does not let the
    /// nonisolated delegate method below read it.
    var openUpdate: @MainActor (_ version: String?) -> Void = { _ in }

    override init() {
        super.init()
        UNUserNotificationCenter.current().delegate = self
    }
}

extension Notifier: UNUserNotificationCenterDelegate {
    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse
    ) async {
        let request = response.notification.request
        guard request.identifier == UpdateReminders.notificationID else {
            return  // What the app already did with its own notifications.
        }
        guard response.actionIdentifier == UNNotificationDefaultActionIdentifier else { return }
        await openUpdate(request.content.userInfo[UpdateReminders.versionKey] as? String)
    }
}
```

Next to `reminders.showUpdate`, in the app's `init`:

```swift
reminders.allowsNotification = { true }  // Or the app's own switch for this kind of notification.
notifier.openUpdate = { [weak reminders] version in reminders?.openUpdate(version: version) }
```

If the helper has its own way to post, use it in `post(_:)`, but only if it says whether the system accepted the notification; if it cannot, ask the user before changing it. If it posts with its own identifiers, withdraw through it too. In an `@Observable` helper, mark `openUpdate` with `@ObservationIgnored`.

## Downloading on its own and "Restart to Update"

With automatic downloads on (`SUAutomaticallyUpdate = YES`, or the person's switch), a scheduled check downloads the update with no window, and Sparkle installs it when the app quits, whatever the delegate returns. Before that Sparkle offers it only if it is critical, a major upgrade, or informational; if installing needs authorization; or if the app has not quit for `SUScheduledImpatientCheckInterval` (one week). It does so in its alert or, outside immediate focus, through the app's reminders.

Once the update is ready, Sparkle calls `updater(_:willInstallUpdateOnQuit:immediateInstallationBlock:)`. What the delegate returns decides who offers it:

| Returns | Installing at once | Sparkle meanwhile |
|---|---|---|
| `true` | The app may call the block at any time: it installs the update and relaunches with no window. If the person cancels quitting, it can be called again. | Stops until the app quits: no newer version is looked for, no alert is shown (not even for a critical update), and `canCheckForUpdates` stays `false`. |
| `false` | The block must not be used. | Goes on: it offers a critical update right away and any other after the week, and a manual check offers it. |

For "Restart to Update", keep the update and the block and return `true`; the menu item is then the only way the person sees it. Return `false` for a critical update, so it is offered at once. Forget both when the cycle finishes (`updater(_:didFinishUpdateCycleFor:error:)`): after `true` that only happens when installing failed, and the block then does nothing.

`waiting` is an update Sparkle found and the app has to show; `readyToInstall` is one already downloaded. `UpdateReminders` keeps both:

```swift
import Sparkle
import SwiftUI

extension UpdateReminders {
    func updater(
        _ updater: SPUUpdater, willInstallUpdateOnQuit item: SUAppcastItem,
        immediateInstallationBlock immediateInstallHandler: @escaping () -> Void
    ) -> Bool {
        guard !item.isCriticalUpdate else { return false }  // Offered right away: Sparkle's alert or `waiting`.
        becameReadyToInstall(
            WaitingUpdate(displayVersion: item.displayVersionString, version: item.versionString),
            install: immediateInstallHandler)
        return true  // The app's menus offer it; Sparkle still installs it on quit.
    }

    func updater(_ updater: SPUUpdater, didFinishUpdateCycleFor updateCheck: SPUUpdateCheck, error: (any Error)?) {
        forgetReadyToInstall()
    }
}

/// "Check for Updates…", or "Restart to Update…" once an update has been downloaded.
struct UpdateCommand: View {
    let updater: AppUpdater
    let reminders: UpdateReminders

    var body: some View {
        if let ready = reminders.readyToInstall {
            Button {
                reminders.restartToUpdate()
            } label: {
                Text("Restart to Update to MyApp \(ready.displayVersion) (\(ready.version))",
                     comment: "Menu item; the first variable is the new version, the second its build number.")
            }
        } else {
            CheckForUpdatesButton(updater: updater)
        }
    }
}
```

- It takes the place of "Check for Updates…" wherever that is: the app menu and the status item's menu. Tell the user so.
- Show `displayVersionString`; add the build (`versionString`) only when several releases share a version.
- While it is offered, `canCheckForUpdates` is `false`, so "Check Now" in Settings is disabled until the app restarts: tell the user. Showing `UpdateCommand` there too is their choice.
- Turning automatic downloads off later does not cancel an update already downloaded.
- Give every text with a variable a comment for translators, as the samples do. Outside views, use `String(localized:comment:)`.

Sources:
- https://sparkle-project.org/documentation/gentle-reminders/
- https://sparkle-project.org/documentation/customization/
- Sparkle 2.11.2 headers: `SPUStandardUserDriverDelegate.h`, `SPUUpdaterDelegate.h`
- https://developer.apple.com/design/human-interface-guidelines/the-menu-bar
- https://developer.apple.com/design/human-interface-guidelines/notifications
- https://developer.apple.com/documentation/appkit/nsapplication/activationpolicy()
- https://developer.apple.com/documentation/usernotifications/unusernotificationcenterdelegate
- https://developer.apple.com/documentation/usernotifications/unusernotificationcenter/add(_:withcompletionhandler:)
