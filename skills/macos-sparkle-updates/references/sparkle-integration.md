# Sparkle integration

## Contents

- Add the framework
- Sparkle's licence
- Info.plist keys
- Updater object (SwiftUI, AppKit)
- Settings UI
- Showing a waiting update: menu, window, notification
- Downloading on its own and "Restart to Update"
- Delegate hooks worth knowing
- Sandboxed apps
- Other app types (Catalyst, plug-ins)
- Existing Sparkle setups
- Local development

## Add the framework

- **Swift Package Manager** (preferred): add `https://github.com/sparkle-project/Sparkle` to the project and link its `Sparkle` product to the target that owns updates, nothing else. Pin the exact version (Sparkle's latest stable release) so the build, the committed licence, and the tools always match one release. Keep an existing version pin unless the user agreed to raise it (see "Existing Sparkle setups"). Two routes:
  - **From the command line** (both project formats: the classic `project.pbxproj` and Xcode 27's JSON `project.xcproj`; for a JSON project this is the route to use). Check the commands first with `xcrun xcodeproj pkg add --help` and `xcrun xcodeproj pkg link --help`; `-P` can be left out when the folder holds only one project:

    ```sh
    xcrun xcodeproj pkg list -P App.xcodeproj         # Sparkle already there? Which targets link it?
    xcrun xcodeproj target list -P App.xcodeproj      # exact name of the target that owns updates
    xcrun xcodeproj pkg add https://github.com/sparkle-project/Sparkle --exact 2.11.1 -P App.xcodeproj
    xcrun xcodeproj pkg link Sparkle --package Sparkle --target APP_TARGET -P App.xcodeproj
    xcrun xcodeproj pkg list -P App.xcodeproj         # check: Sparkle -> APP_TARGET only
    ```

    Replace `2.11.1` with the latest stable release. Do not pass `--embed`: for an app target Xcode embeds and signs a package's dynamic framework by itself (check `Contents/Frameworks/Sparkle.framework` in the built app). Only if the project's JSON file is kept in canonical form (the repository's scripts, hooks, or docs run `xcprojformatter`, or `xcrun xcprojformatter App.xcodeproj | diff - App.xcodeproj/project.xcproj` printed nothing before the edit), format it afterwards with `xcrun xcprojformatter --update App.xcodeproj`. Then resolve and build (`xcodebuild -resolvePackageDependencies` and the build in step 7). If `xcodebuild` stays at `Checking out … of package ‘Sparkle’`, it is waiting for a Keychain dialog about a saved github.com login. Sparkle is public and needs none: stop it and run it again with `-packageAuthorizationProvider netrc`.
  - **In Xcode** (projects that are not JSON, or when the user prefers): File › Add Package Dependencies…, the URL above, Dependency Rule "Exact Version", and add the `Sparkle` product only to the target that owns updates.
- **Carthage**: `binary "https://sparkle-project.org/Carthage/Sparkle.json"` only (building from source strips signing information), embed as Embed & Sign. Tools come from the GitHub release.
- **Manual**: embed `Sparkle.framework` as Embed & Sign. Any custom copy step must preserve symlinks and permissions.
- **Runpath, every route**: the target's Runpath Search Paths (`LD_RUNPATH_SEARCH_PATHS`) must include `@executable_path/../Frameworks`, as Sparkle's setup page says. Xcode's app template sets it, but a target created another way may lack it, and then the app builds and quits at launch with `Library not loaded: @rpath/Sparkle.framework`. Check it in step 1 (`xcodebuild -showBuildSettings … | grep LD_RUNPATH_SEARCH_PATHS`); if it is missing, add `$(inherited) @executable_path/../Frameworks` as one of the planned changes.
- CocoaPods is not supported.
- Use Sparkle's latest stable release on its GitHub releases page, 2.11.1 or later, never a beta or pre-release. Read security fixes in the release notes and in Sparkle's GitHub security advisories: its "Security and Reliability" page does not list every release.
- Once the package is added (step 4), use its tools; before that, use the release archive's `bin/` folder. SPM tools (`generate_keys`, `generate_appcast`, `sign_update`, `BinaryDelta`) are in `SourcePackages/artifacts/sparkle/Sparkle/bin/` inside the project's DerivedData (Xcode: right-click the package > Show in Finder, then go up from `checkouts`).

## Sparkle's licence

Sparkle is MIT licensed, and its `LICENSE` (Sparkle's notice plus the licences of the code it includes, such as bsdiff and sais) must ship with the app. `Sparkle.framework` from the package carries no licence file, and the package's folders are no source for the build: their path changes under `xcodebuild archive`, and a script phase with user script sandboxing (`ENABLE_USER_SCRIPT_SANDBOXING = YES`, which Xcode's app templates set) may read and write only the files it declares. So, with the user's approval like any other project edit:

1. Commit the `LICENSE` of the pinned version into the repository, next to the app's other third-party notices if it has a place for them (for example `ThirdParty/Sparkle/LICENSE`; follow the project's layout). Take it from the release archive or the resolved package (`SourcePackages/checkouts/Sparkle/LICENSE` in DerivedData, same file), and check it is the pinned version's (`https://github.com/sparkle-project/Sparkle/blob/VERSION/LICENSE`).
2. Copy it into the app's resources with a Run Script phase on the target that owns updates, which declares the file as its input and the copy as its output:

   ```sh
   xcrun xcodeproj target phase add-script -P App.xcodeproj --target APP_TARGET \
     --name "Copy Sparkle licence" \
     --input '$(SRCROOT)/ThirdParty/Sparkle/LICENSE' \
     --output '$(TARGET_BUILD_DIR)/$(UNLOCALIZED_RESOURCES_FOLDER_PATH)/Sparkle-LICENSE.txt' \
     --script 'cp -f "${SCRIPT_INPUT_FILE_0}" "${SCRIPT_OUTPUT_FILE_0}"'
   ```

   Keep `-f`: the package's `LICENSE` is read-only, a copy keeps that mode, and a plain `cp` then fails with "Permission denied" on the next build. In Xcode: Build Phases › + › New Run Script Phase, with the same script, Input Files, and Output Files. Then format a canonical JSON project as above.
3. Show it wherever the app lists third-party licences (an About window, an Acknowledgements view, a Settings pane, a credits file), reading `Bundle.main.url(forResource: "Sparkle-LICENSE", withExtension: "txt")`. If the app has no such place, ask the user where it goes before adding one.
4. When Sparkle's version changes, replace the committed `LICENSE` with the new version's in the same change.

## Info.plist keys

Required:

| Key | Value |
|---|---|
| `SUFeedURL` | HTTPS URL of the appcast. Keep it in Info.plist even if the feed is also chosen at runtime. |
| `SUPublicEDKey` | Base64 public key printed by `generate_keys`. No key yet: an empty string, never a missing key (below). |

If the user will create the EdDSA key later, add `SUPublicEDKey` as an empty string. Sparkle then refuses to start ("The EdDSA public key is not valid"), so an app without its key is noticed at the first launch. With the key missing altogether, a code-signed app with an HTTPS feed does start: it only logs an error and accepts updates on Apple's code signature alone, which Sparkle has deprecated (2.11.1 `SPUUpdater.m`).

`CFBundleVersion` must increase with every release and be numeric (`x`, `x.y`, or `x.y.z`); Sparkle compares it with `sparkle:version`. Custom version comparators are deprecated. Use `CFBundleShortVersionString` for the human-readable version.

### Choosing the update policy

Apple sets no update policy for apps distributed with Developer ID: the App Review Guidelines' update rule (2.4.5) applies only to the Mac App Store. Its rules still apply to what the app shows: consent before any notification, and a notification only for something new (HIG Notifications). The policy is the user's choice among Sparkle's options, asked in step 2:

| Decision | Options (Info.plist) |
|---|---|
| Automatic checks | Sparkle asks the person on the second launch (default; `SUPromptUserOnFirstLaunch = YES` asks on the first). Since Sparkle 2.4 the same prompt offers automatic download, preset from `SUAutomaticallyUpdate`. Or on from the first launch without asking (`SUEnableAutomaticChecks = YES`), or off (`NO`). |
| Installing | The person may turn on automatic download and install (default). Or always ask (`SUAllowsAutomaticUpdates = NO`). Or download on its own and install on quit (`SUAutomaticallyUpdate = YES`), with "Restart to Update" if the user wants it (see "Downloading on its own"). |
| Settings | Two toggles, or one switch for both, and "Check Now" (see Settings UI). |

Policy keys (set only when the user's decision differs from the default; runtime APIs are for user changes, not defaults):

| Key | Default and meaning |
|---|---|
| `SUEnableAutomaticChecks` | Unset: Sparkle asks the user on the second launch; since 2.4 the prompt also offers automatic download. `YES`/`NO`: enable/disable scheduled checks without asking. |
| `SUPromptUserOnFirstLaunch` | `NO`. `YES` asks on first launch; requires `SUEnableAutomaticChecks` to be unset. |
| `SUScheduledCheckInterval` | `86400` seconds; minimum 1 hour. |
| `SUAutomaticallyUpdate` | `NO`. `YES` downloads and installs silently by default; the user is still asked when authorization is needed or, unless the delegate takes over the install (see "Downloading on its own"), after `SUScheduledImpatientCheckInterval`. |
| `SUScheduledImpatientCheckInterval` | `604800` seconds. Must be greater than `SUScheduledCheckInterval`. |
| `SUAllowsAutomaticUpdates` | Unset: the user is offered automatic install when checks are on. `NO`: always ask before installing. `YES`: allow it even with checks off. |
| `SUEnableSystemProfiling` | `NO`. Profiles are only useful if `SUFeedURL` points at a server script that records them. |
| `SUShowReleaseNotes` | `YES`. |
| `SUDefaultsDomain` | Only if the app keeps preferences in an App Group suite. |

Security:

| Key | Notes |
|---|---|
| `SUVerifyUpdateBeforeExtraction` | `NO`. Verifies the EdDSA signature before extracting. Required for `.aar` archives, for signed feeds, and when `SUAllowsKeyRotationBeforeExtraction` is `NO`. With it on, changing EdDSA keys later is only possible through a Developer ID signed, notarized, and stapled DMG update. |
| `SURequireSignedFeed` | `NO`. Requires signed appcast and release notes. Requires `SUVerifyUpdateBeforeExtraction`. |
| `SURequireFeedBundleIdentifier` | `NO`. Since 2.11; Sparkle recommends it with signed feeds. Accepts only a feed whose channel has a `sparkle:bundleIdentifier` equal to the app's, so another product's feed signed with the same key is refused. Requires `SURequireSignedFeed`. `generate_appcast` 2.11 or later writes the element. |
| `SUSignedFeedFailureExpirationInterval` | `1728000` (20 days). Fallback if feed signing keeps failing; not for `.pkg` updates. `0` disables it and, since 2.11, also turns off EdDSA key rotation. |
| `SUAllowsKeyRotationBeforeExtraction` | `YES`. Since 2.11. `NO` removes the DMG fallback for a changed EdDSA key: if the key is lost, installed copies can only be updated by hand. Requires `SUVerifyUpdateBeforeExtraction`. |
| `SUAllowsPackageUpdates` | `YES`. Since 2.11. `NO` refuses `.pkg` updates. Set it in an app that takes none and shares its EdDSA key with a product that does, unless the app's feed is signed. |
| `SUAllowedURLSchemes`, `SUEnableJavaScript` | Only if release notes need custom URL schemes or JavaScript. With JavaScript, sign the feed. |

If a key's prerequisite is missing, the updater does not start: the app shows "Unable to Check For Updates" and Console names the missing key.

Feeds and downloads must be HTTPS: App Transport Security blocks plain HTTP. The one exception is the local test before publishing in [testing.md](testing.md#local-test-before-publishing), which reaches `http://localhost`; never ship a feed that is not HTTPS, and add no ATS exception for that test.

## Updater object

Create one `SPUStandardUpdaterController` for the app's lifetime, owned by the app (the `App` struct or the app delegate). No other API calls are needed for scheduled checks. `SPUUpdater` and `SPUStandardUpdaterController` are main-actor types in Swift; `canCheckForUpdates`, `automaticallyChecksForUpdates`, `automaticallyDownloadsUpdates`, and `allowsAutomaticUpdates` are KVO compliant. Sparkle holds its `updaterDelegate` and `userDriverDelegate` weakly: keep them alive as long as the controller.

SwiftUI: one `@Observable` model, main-actor isolated by the target's default isolation (see Requirements in `SKILL.md`), owns the controller and mirrors the KVO properties the UI reads. The app owns it with `@State private var … = AppUpdater()` (private, with its initial value at the declaration, so SwiftUI creates it once); never give a `@State` property an initial value and also assign it in `init` (with SDK 27, `@State` is a macro: that fails to compile, or the assignment is ignored).

```swift
import Sparkle
import SwiftUI

@main
struct MyApp: App {
    @State private var updater = AppUpdater()

    var body: some Scene {
        WindowGroup { ContentView() }
            .commands {
                CommandGroup(after: .appInfo) {
                    CheckForUpdatesButton(updater: updater)
                }
            }
        Settings { UpdaterSettingsView(updater: updater) }
    }
}

/// Owns the app's one updater and mirrors the KVO-compliant `SPUUpdater` properties the UI reads.
@Observable
final class AppUpdater {
    private(set) var canCheckForUpdates = false
    private(set) var allowsAutomaticUpdates = false
    private var checksAutomatically = false
    private var downloadsAutomatically = false

    @ObservationIgnored private let controller: SPUStandardUpdaterController
    @ObservationIgnored private let delegates: [AnyObject]
    @ObservationIgnored private var observations: [NSKeyValueObservation] = []

    init(updaterDelegate: (any SPUUpdaterDelegate)? = nil,
         userDriverDelegate: (any SPUStandardUserDriverDelegate)? = nil) {
        // Sparkle holds its delegates weakly; keep them alive as long as the controller.
        delegates = [updaterDelegate, userDriverDelegate].compactMap { $0 }
        controller = SPUStandardUpdaterController(
            startingUpdater: true, updaterDelegate: updaterDelegate, userDriverDelegate: userDriverDelegate)
        observations = [
            mirror(\.canCheckForUpdates) { $0.canCheckForUpdates = $1 },
            mirror(\.allowsAutomaticUpdates) { $0.allowsAutomaticUpdates = $1 },
            mirror(\.automaticallyChecksForUpdates) { $0.checksAutomatically = $1 },
            mirror(\.automaticallyDownloadsUpdates) { $0.downloadsAutomatically = $1 },
        ]
    }

    // Sparkle persists these two settings itself. The setters run only when the user changes a control.
    var automaticallyChecksForUpdates: Bool {
        get { checksAutomatically }
        set { controller.updater.automaticallyChecksForUpdates = newValue }
    }

    var automaticallyDownloadsUpdates: Bool {
        get { downloadsAutomatically }
        set { controller.updater.automaticallyDownloadsUpdates = newValue }
    }

    /// For one "update automatically" switch in place of the two above (see Settings UI).
    var updatesAutomatically: Bool {
        get { checksAutomatically && downloadsAutomatically }
        set {
            // Sparkle ignores changes to downloads while checks are off: checks go on first and off last.
            if newValue {
                controller.updater.automaticallyChecksForUpdates = true
                controller.updater.automaticallyDownloadsUpdates = true
            } else {
                controller.updater.automaticallyDownloadsUpdates = false
                controller.updater.automaticallyChecksForUpdates = false
            }
        }
    }

    func checkForUpdates() {
        controller.updater.checkForUpdates()
    }

    private func mirror(
        _ keyPath: KeyPath<SPUUpdater, Bool>,
        _ apply: @escaping @MainActor (AppUpdater, Bool) -> Void  // @MainActor makes it Sendable for the KVO handler.
    ) -> NSKeyValueObservation {
        // KVO's handler is a nonisolated @Sendable closure. Sparkle changes these properties on the main thread.
        controller.updater.observe(keyPath, options: [.initial, .new]) { [weak self] _, change in
            MainActor.assumeIsolated {
                guard let self, let value = change.newValue else { return }
                apply(self, value)
            }
        }
    }
}

struct CheckForUpdatesButton: View {
    let updater: AppUpdater

    var body: some View {
        Button("Check for Updates…") { updater.checkForUpdates() }
            .disabled(!updater.canCheckForUpdates)
    }
}
```

The samples rely on main-actor default isolation and add `@MainActor` only where Swift 6.4 still needs it: on the `apply` closure type, which the `@Sendable` KVO handler captures, and `MainActor.assumeIsolated` inside that handler (KVO has no isolated form; a `@MainActor` handler is rejected). If the project's own structure differs (for example a dependency container that owns the model), keep the rules: one controller, the KVO mirror, setters only from user actions.

Sparkle's programmatic-setup and preferences pages still show `ObservableObject`, `@Published`, `@ObservedObject`, Combine's `publisher(for:)`, and the old one-parameter `onChange`. Do not copy them: use the model above.

AppKit: keep the controller in the app delegate and set the menu item's `target` to it and `action` to `#selector(SPUStandardUpdaterController.checkForUpdates(_:))`; the controller enables the item from `canCheckForUpdates`. In a XIB, an `SPUStandardUpdaterController` object wired to the menu item needs no code.

Rules:

- Pass `startingUpdater: false` and call `startUpdater()` later only if the app must finish setup first.
- Never call `checkForUpdatesInBackground` yourself, except right after starting the updater when `automaticallyChecksForUpdates` is `YES`.
- After the user changes channels or feed, call `resetUpdateCycleAfterShortDelay()`.
- Choose the feed at runtime with `SPUUpdaterDelegate.feedURLString(for:)` and channels with `allowedChannels(for:)`. `setFeedURL` is deprecated; if it was used before, call `clearFeedURLFromUserDefaults()` right after starting the updater.

## Settings UI

Sparkle persists these properties in user defaults. Read them for the UI and set them only when the user changes a control; never mirror them in your own defaults. Binding to the model above keeps the toggles in step when Sparkle itself changes a setting (its permission prompt or the checkbox in its update alert):

```swift
struct UpdaterSettingsView: View {
    @Bindable var updater: AppUpdater

    var body: some View {
        Form {
            Toggle("Automatically check for updates", isOn: $updater.automaticallyChecksForUpdates)
            Toggle("Automatically download and install updates", isOn: $updater.automaticallyDownloadsUpdates)
                .disabled(!updater.allowsAutomaticUpdates)
        }
    }
}
```

`allowsAutomaticUpdates` is `NO` while checks are off or when the policy sets `SUAllowsAutomaticUpdates = NO`; in the second case remove the download toggle altogether. Other user-facing properties: `updateCheckInterval` (seconds) and `sendsSystemProfile`. A "Check Now" button in settings calls the same `checkForUpdates()` and uses the same `canCheckForUpdates`.

Some apps offer one switch for both, so that "update automatically" means checking and downloading (step 2 decides). It sets both properties, again only when the user changes it, and needs automatic updates allowed (no `SUAllowsAutomaticUpdates = NO`), because Sparkle then keeps `automaticallyDownloadsUpdates` off:

```swift
struct AutomaticUpdatesSettingsView: View {
    @Bindable var updater: AppUpdater

    var body: some View {
        Form {
            Toggle("Update automatically", isOn: $updater.updatesAutomatically)
            Button("Check Now") { updater.checkForUpdates() }
                .disabled(!updater.canCheckForUpdates)
        }
    }
}
```

The switch must read both properties, as `updatesAutomatically` does: Sparkle's own alert has a checkbox that turns only downloads on or off. If the person turns downloads off there, the switch shows off while the app still checks and asks before installing; a switch that read only checks would stay on with downloads off.

Choose `Toggle` labels that say what happens: with downloads on, an update is downloaded in the background and installed when the app quits (next section).

## Showing a waiting update: menu, window, notification

When a scheduled check finds an update that Sparkle does not show itself, the app shows its own gentle reminder, as Sparkle's gentle-reminders page describes. Sparkle tells the delegate which case it is with `handleShowingUpdate`: `true` when Sparkle shows the update (every user-initiated check, and a scheduled check it shows in immediate focus), `false` when the delegate shows it. The app never brings itself into the Dock, badges the Dock icon, or marks the status item: neither Sparkle nor Apple documents those for this. Where the reminder appears:

| Place | For | Source |
|---|---|---|
| "Update Available: VERSION…" in the status item's menu, above "Check for Updates…" | apps with a status item | Sparkle: in-app indicator; Apple: `MenuBarExtra` |
| An "Update Available" toolbar item in the app's windows | apps with windows, while a window is open | Sparkle: titlebar indicator for regular apps; Apple HIG Toolbars (macOS: every toolbar item also has a menu bar command, here "Check for Updates…") |
| One user notification per version | only when the app has no Dock icon at the moment the update is found (see "Dock icon"), and only with permission | Sparkle: auxiliary, never definitive; apps with a Dock icon should not post one. Apple HIG Notifications |

All three come from one `SPUStandardUserDriverDelegate`, which:

1. returns `true` from `supportsGentleScheduledUpdateReminders`;
2. returns `immediateFocus` from `standardUserDriverShouldHandleShowingScheduledUpdate(_:andInImmediateFocus:)`, so Sparkle shows its alert only when it would get focus (near launch, or after the system was idle) and never leaves it behind other windows;
3. in `standardUserDriverWillHandleShowingUpdate(_:forUpdate:state:)`, returns at once when `handleShowingUpdate` is `true` and otherwise sets the reminder. Do not decide with `state.userInitiated`: a scheduled check in immediate focus is not user-initiated, yet Sparkle already shows its alert, so the app would add a second reminder;
4. clears the reminder and withdraws the notification in `standardUserDriverDidReceiveUserAttention(forUpdate:)` (the user brought the alert into focus, installed, skipped, or dismissed) and `standardUserDriverWillFinishUpdateSession()`. Choosing any reminder calls `checkForUpdates()`, which shows Sparkle's window in focus (since 2.11 also from the status item of an app that is not active: add no `NSApp.activate` of your own).

### Dock icon

Sparkle's page reserves notifications for background (dockless) apps; an app with a Dock icon waits until the user comes back to it. Step 1 of the workflow records which kind of app this is:

- **Always in the Dock** (activation policy `.regular` for its whole life, the default without `LSUIElement`): no notification, ever. Step 2 does not offer one; the reminders stay in the window and any status item.
- **Never in the Dock** (`LSUIElement = YES`, or `setActivationPolicy(.accessory)` at launch and never changed): the notification follows the rules below.
- **A Dock icon that comes and goes** (the app calls `setActivationPolicy` while it runs, for example to show the icon while a window is open, or to follow a user setting): decide at the moment, as follows.

The rule for every app: read `NSApp.activationPolicy()` when the update is found (step 3 above, with `handleShowingUpdate` `false`). `.regular` posts no notification; `.accessory` (or `.prohibited`) posts it. If the app loses its Dock icon later while the update still waits, it calls `appDidBecomeDockless()` right after its own `setActivationPolicy(.accessory)`, which posts the notification then if that version was never notified; without that call nothing is posted for that update, and the status item's menu still shows it. Getting the Dock icon back withdraws nothing: the notification goes when the user attends to the update. The app keeps its own rule for when it shows a Dock icon; updates never change it.

### Notification

The notification follows what step 1 found:

Step 2 asks whether to add it. On no, the reminder stays in the menu and the window. On yes:

- **The app already uses notifications** (`UNUserNotificationCenter`, a notification helper, or a `requestAuthorization` call): the reminder goes through them.
  - Set `allowsNotification` to read the app's own switch for this kind of notification if it has one (`{ settings.notifiesAboutUpdates }`), otherwise `{ true }`. Leave `requestsNotificationPermission` off: the app's own permission applies.
  - If the app has a helper, post through it in place of `post(_:)`'s body, and keep the rule that follows. The helper must say whether the notification was handed to the system (a result or a thrown error); if it cannot, ask the user before changing it. Withdraw through the helper too if it posts with its own identifiers.
  - Forward this notification's response from the app's existing `UNUserNotificationCenter` delegate to `openUpdate(version:)`, with the version stored in its `userInfo`. Never add a second delegate, permission prompt, or notification system.
- **The app does not use notifications:** step 2 has said that adding it makes the app ask its users for notification permission. Add it with the user's approval like any other project edit: `allowsNotification = { true }`, `requestsNotificationPermission = true`, and the reminders as the notification center's delegate.
  - Permission is requested where Sparkle's page does: in `updater(_:willScheduleUpdateCheckAfterDelay:)`, after the user has allowed automatic checks.

Either way:
- Post one notification per new update version, never again for the same version. Store the notified version only after the notification was handed to the system (`UNUserNotificationCenter.add` returned without error), never before posting: a version found while the app's switch was off, permission was not granted, the app had a Dock icon, or the post failed is notified the next time it is found while those allow it.
- Withdraw it (delivered and pending) when the user attends to the update or the update session ends, and when it was posted after the user had already attended to it.
- It outlives the app: an update installed on quit, or by hand, leaves it in Notification Center. At launch, withdraw it if its version is not newer than the running one. If the person still opens one for a version already installed, bring the app's window forward and do not check for updates.
- Use a short title, no app name, and a complete sentence (HIG), and request no badge.

Sparkle declares `SPUStandardUserDriverDelegate` without `@MainActor` but calls it on the main thread. Conform with an isolated conformance (`@MainActor SPUStandardUserDriverDelegate`), which the compiler checks statically; do not use `@preconcurrency`, which only silences the mismatch and checks at run time:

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

    /// See "Downloading on its own" below.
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

An app with windows and a status item wires all three; an app with only one of them keeps that part. An app whose Dock icon comes and goes also calls `reminders.appDidBecomeDockless()` where it sets `.accessory`. With the `@State` macro, give both properties their value only in `init`:

```swift
@main
struct MenuBarApp: App {
    @State private var reminders: UpdateReminders
    @State private var updater: AppUpdater

    init() {
        let reminders = UpdateReminders()
        let updater = AppUpdater(updaterDelegate: reminders, userDriverDelegate: reminders)
        reminders.showUpdate = { [weak updater] in updater?.checkForUpdates() }
        // Update notification (see above), only for an app that is dockless at least some of the time.
        // App already uses notifications: allowsNotification only ({ true }, or its own switch),
        // and its own delegate forwards to openUpdate(version:). No notifications yet and the user said yes:
        // all three lines, and this file imports UserNotifications.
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

Apple's Human Interface Guidelines (The menu bar › Menu bar extras) say the system hides menu bar extras when it needs room for app menus or when there are too many, and that apps should not rely on their presence. So the menu item alone may go unseen; tell the user. Sparkle says a notification may not be delivered or allowed either, so it complements the menu and window reminders and never replaces them.

## Downloading on its own and "Restart to Update"

With automatic downloads on (`SUAutomaticallyUpdate = YES`, or the person's switch), a scheduled check downloads the update in the background and Sparkle installs it when the app quits. What the person sees, from Sparkle's headers and its customization and gentle-reminders pages:

- **Nothing while it downloads.** Sparkle tells the updater delegate `updater(_:willInstallUpdateOnQuit:immediateInstallationBlock:)` once the update is ready.
- **Installed on quit**, whatever the delegate returns. The next launch is the new version.
- **Offered before that only in three cases**, in Sparkle's alert or, outside immediate focus, by the app's gentle reminders if it has them ("Update Available: VERSION…"):
  - the update is critical, a major upgrade, or informational only (the last two are not downloaded on their own);
  - installing needs authorization (the app's folder is not writable by the person);
  - the app has not quit for `SUScheduledImpatientCheckInterval` (one week by default).
- **Manual checks** ("Check for Updates…") show Sparkle's window.

What the delegate returns decides who offers the downloaded update. Either way Sparkle installs it when the app quits:

| Returns | Installing at once | Sparkle meanwhile |
|---|---|---|
| `true` | The app may call the block at any time: it installs the update and relaunches with no window. If the person cancels quitting, the block can be called again. | The update cycle stops until the app quits: no newer version is looked for, no alert is shown (not for a critical update, nor after a week), and `canCheckForUpdates` stays `false`. |
| `false` | The block must not be used. | Its schedule goes on with this update: it offers a critical one right away and any other after `SUScheduledImpatientCheckInterval` (in its alert or through the gentle reminders, as above), and a manual check offers it. It looks for a newer version only once this one is installed or skipped. |

To offer the update as "Restart to Update" in the app's menus, the delegate keeps the update and the block and returns `true`: from then on the menu item is the only way the person sees it. Return `false` for a critical update, so that it is offered at once and not held back until the person looks in a menu for "Restart to Update". With `UpdateReminders`, expect Sparkle's alert only when the download ends within about 3 seconds of launch; later, the reminder shows it. Forget the update and the block when the cycle finishes (`updater(_:didFinishUpdateCycleFor:error:)`): after `true` that only happens when installing failed, and the block then does nothing.

This is not the gentle reminder above: `waiting` is an update Sparkle would show and has not installed, `readyToInstall` one already downloaded. `UpdateReminders` keeps both, and its `SPUUpdaterDelegate` extension implements the two methods:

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

Rules:
- Put the item wherever "Check for Updates…" is: the app menu and the status item's menu. Apple's HIG lets a menu item's title follow the current state.
- Show the version the person knows (`displayVersionString`). Add the build (`versionString`) when several releases share a version, for example betas.
- Give every update text with a variable a comment for translators that says what each variable is, by position (Apple's SwiftUI localization guidance), as the samples do. SwiftUI's `Button` and `Text` localize string literals by themselves; outside views use `String(localized:comment:)`.
- While "Restart to Update" is offered, `canCheckForUpdates` is `false`, so a "Check Now" button in Settings is disabled until the app restarts. Tell the user; showing `UpdateCommand` there as well is their choice.
- Turning automatic downloads off later does not cancel a downloaded update: Sparkle still installs it on quit.
- Test it as in [testing.md](testing.md) (test plan, item 12).

## Delegate hooks worth knowing

`SPUUpdaterDelegate`, only when the app needs them (Objective-C selectors; check the API reference or the generated Swift interface for the Swift names):

- `updater:willInstallUpdateOnQuit:immediateInstallationBlock:`: an update downloaded on its own is ready to install when the app quits; the return value decides whether the app or Sparkle offers it (see the section above).
- `updater:shouldPostponeRelaunchForUpdate:untilInvokingBlock:`, `updaterShouldRelaunchApplication:`, `updaterWillRelaunchApplication:`: save state or delay the relaunch.
- `updater:didAbortWithError:`, `updater:didFinishUpdateCycleForUpdateCheck:error:`: logging and diagnostics.
- `updater:mayPerformUpdateCheck:error:`: block checks temporarily (for example during an export). `updaterMayCheckForUpdates:` is deprecated.

Do not use `bestValidUpdateInAppcast:forUpdater:` when channels or appcast elements can express the rule.

## Sandboxed apps

Only if the app has `com.apple.security.app-sandbox`. Non-sandboxed apps must not set these keys.

1. `SUEnableInstallerLauncherService = YES`.
2. Add to the app's entitlements:

   ```xml
   <key>com.apple.security.temporary-exception.mach-lookup.global-name</key>
   <array>
       <string>$(PRODUCT_BUNDLE_IDENTIFIER)-spks</string>
       <string>$(PRODUCT_BUNDLE_IDENTIFIER)-spki</string>
   </array>
   ```

3. Only if the app lacks `com.apple.security.network.client`: `SUEnableDownloaderService = YES`. Drawbacks: release notes fall back to a legacy web view, version-adapted release notes do not work, and external content in notes may fail. Adding the network client entitlement is often simpler.
4. Archive and export with Xcode so Sparkle's XPC services and helpers are re-signed. Never add `--deep` to `OTHER_CODE_SIGN_FLAGS` or build scripts.
5. If Xcode cannot attach while debugging, disable "Debug XPC services used by app" in the scheme.
6. Since 2.11, a sandboxed app can only update the bundle that contains its copy of Sparkle, never another app.

Non-sandboxed apps may remove the unused XPC services with an install-only run script; follow the "Removing XPC Services" section of Sparkle's sandboxing guide.

## Other app types

- **Mac Catalyst**: Sparkle runs from an AppKit bundle plug-in loaded by the Catalyst app. HTML release notes cannot be shown; use Markdown or plain text release notes, or `SUShowReleaseNotes = NO`.
- **Plug-ins, preference panes, and other non-app bundles**: do not inject Sparkle into a host process. Use an out-of-process updater (`SPUUpdater` with `hostBundle`/`applicationBundle`, or `sparkle-cli` built from source) and `SURelaunchHostBundle` if needed. Treat this as advanced and confirm the approach with the user.
- **Helpers and login items**: keep the updater in the main app only.

## Existing Sparkle setups

- An existing Sparkle 2 integration follows the same rules: one controller, settings set only from user actions, no `setFeedURL`, no re-signing scripts for Sparkle's helpers (Xcode's archive and export signs them).
- Sparkle 1 (`SUUpdater`, `+[SUUpdater sharedUpdater]`) or DSA keys (`SUPublicDSAKeyFile`, `SUPublicDSAKey`, `sparkle:dsaSignature`) are outside this skill. Stop, tell the user, and point them to Sparkle's Upgrading and "Migrating to EdDSA from DSA" pages: a wrong migration strands installed copies.
- An app below 2.11.1 lacks published security fixes. Name those that apply, from Sparkle's security advisories: a sandbox escape in sandboxed apps (up to 2.10.1, fixed in 2.11), memory-safety errors when applying delta updates (up to 2.11.0, fixed in 2.11.1), and, below 2.9.6, local privilege escalations.
- When raising Sparkle's version, read the Upgrading page for each minor version crossed. Change the exact pin, replace the committed Sparkle `LICENSE` with the new version's, and use the new version's tools in the same change. For 2.11: add `SURequireFeedBundleIdentifier` if the feed is signed, sign the feed if the app takes `.pkg` updates or enables JavaScript in release notes, and check that no sandboxed app updates another app.
- An existing integration that ships no Sparkle licence gets one as in "Sparkle's licence".

## Local development

Hardened Runtime enables library validation, so an ad-hoc signed debug build may fail to load Sparkle. Sign debug builds with `Apple Development`, or disable library validation for Debug only. This does not affect Developer ID builds.

So that a development build does not check for updates on its own, pass `-SUEnableAutomaticChecks NO` as a launch argument (the scheme's Run › Arguments), as `SPUUpdater.h` says for testing environments. It applies only to that run and changes none of the person's settings. Do not compile Sparkle out with `#if DEBUG` or set `automaticallyChecksForUpdates` in code: the build you test should run the same update code you ship, and "Check for Updates…" still works for testing.

Sources:
- https://sparkle-project.org/documentation/
- https://sparkle-project.org/documentation/customization/
- https://sparkle-project.org/documentation/programmatic-setup/
- https://sparkle-project.org/documentation/preferences-ui/
- https://sparkle-project.org/documentation/gentle-reminders/
- https://sparkle-project.org/documentation/sandboxing/
- https://sparkle-project.org/documentation/bundles/
- https://sparkle-project.org/documentation/upgrading/
- https://sparkle-project.org/documentation/api-reference/
- Sparkle 2.11.1 headers: `SPUUpdater.h`, `SPUStandardUpdaterController.h`, `SPUStandardUserDriverDelegate.h`, `SPUUpdaterDelegate.h`
- Sparkle 2.11.1 `LICENSE`: https://github.com/sparkle-project/Sparkle/blob/2.11.1/LICENSE
- https://github.com/sparkle-project/Sparkle/security/advisories
- `xcrun xcodeproj pkg add --help`, `xcrun xcodeproj pkg link --help`, `xcrun xcodeproj target phase add-script --help`, `xcrun xcprojformatter --help` (Xcode 27)
- https://developer.apple.com/documentation/xcode/adding-package-dependencies-to-your-app
- https://developer.apple.com/documentation/appkit/nsapplication/activationpolicy-swift.enum
- https://developer.apple.com/documentation/appkit/nsapplication/activationpolicy()
- https://developer.apple.com/documentation/appkit/nsapplication/setactivationpolicy(_:)
- https://developer.apple.com/documentation/observation
- https://developer.apple.com/documentation/swiftui/state
- https://developer.apple.com/documentation/swiftui/menubarextra
- https://developer.apple.com/design/human-interface-guidelines/the-menu-bar
- https://developer.apple.com/design/human-interface-guidelines/toolbars
- https://developer.apple.com/design/human-interface-guidelines/notifications
- https://developer.apple.com/documentation/usernotifications
- https://developer.apple.com/documentation/usernotifications/unusernotificationcenter/add(_:withcompletionhandler:)
- https://developer.apple.com/documentation/usernotifications/unnotificationsettings/authorizationstatus
- https://developer.apple.com/documentation/usernotifications/unerror/code/notificationsnotallowed
