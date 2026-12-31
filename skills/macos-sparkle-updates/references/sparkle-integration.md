# Sparkle integration

## Contents

- Add the framework
- Sparkle's licence
- Info.plist keys
- Updater object (SwiftUI, AppKit)
- Settings UI
- Delegate hooks worth knowing
- Sandboxed apps
- Other app types (Catalyst, plug-ins)
- Existing Sparkle setups
- Local development

Reminders, the update notification, and "Restart to Update" are in [waiting-updates.md](waiting-updates.md).

## Add the framework

- **Which version**: the latest stable release on Sparkle's GitHub releases page, 2.11.2 or later, never a beta. If you cannot reach that page, use 2.11.2, stable on 31 December 2026, and tell the user to look for a newer one: never leave a placeholder in a command. Security fixes are in the release notes and in its GitHub security advisories: the "Security and Reliability" page does not list every release.
- **Swift Package Manager** (preferred): link the `Sparkle` product only to the target that owns updates, and pin the exact version, so the build, the committed licence, and the tools match one release. Keep an existing pin unless the user agreed to raise it (see "Existing Sparkle setups"). Two routes:
  - **From the command line** (any project format, and the route for Xcode 27's JSON `project.xcproj`). Check the commands first with `--help`; `-P` can be left out when the folder holds only one project:

    ```sh
    xcrun xcodeproj pkg list -P App.xcodeproj         # Sparkle already there? Which targets link it?
    xcrun xcodeproj target list -P App.xcodeproj      # exact name of the target that owns updates
    xcrun xcodeproj pkg add https://github.com/sparkle-project/Sparkle --exact 2.11.2 -P App.xcodeproj
    xcrun xcodeproj pkg link Sparkle --package Sparkle --target APP_TARGET -P App.xcodeproj
    xcrun xcodeproj pkg list -P App.xcodeproj         # check: Sparkle -> APP_TARGET only
    ```

    Replace `2.11.2` with the latest stable release. Do not pass `--embed`: for an app target Xcode embeds and signs a package's dynamic framework by itself (check `Contents/Frameworks/Sparkle.framework` in the built app). Only if the project's JSON file is kept in canonical form (the repository's scripts, hooks, or docs run `xcprojformatter`, or `xcrun xcprojformatter App.xcodeproj | diff - App.xcodeproj/project.xcproj` printed nothing before the edit), format it afterwards with `xcrun xcprojformatter --update App.xcodeproj`. Then resolve and build (`xcodebuild -resolvePackageDependencies` and the build in step 7). If `xcodebuild` stays at `Checking out … of package ‘Sparkle’`, it is waiting for a Keychain dialog about a saved github.com login. Sparkle is public and needs none: stop it and run it again with `-packageAuthorizationProvider netrc`.
  - **In Xcode** (projects that are not JSON, or when the user prefers): File › Add Package Dependencies…, the URL above, Dependency Rule "Exact Version", and add the `Sparkle` product only to the target that owns updates.
- **Carthage**: `binary "https://sparkle-project.org/Carthage/Sparkle.json"` only (building from source strips signing information), embed as Embed & Sign. Tools come from the GitHub release.
- **Manual**: embed `Sparkle.framework` as Embed & Sign. Any custom copy step must preserve symlinks and permissions.
- **Runpath, every route**: the target's Runpath Search Paths (`LD_RUNPATH_SEARCH_PATHS`) must include `@executable_path/../Frameworks`. A target not made from Xcode's app template may lack it, and then the app builds and quits at launch with `Library not loaded: @rpath/Sparkle.framework`. If step 1 found it missing: `xcrun xcodeproj setting set-multi LD_RUNPATH_SEARCH_PATHS '$(inherited)' '@executable_path/../Frameworks' --target APP_TARGET -P App.xcodeproj`. It replaces the whole list: read it first with `setting get`, and pass the values already there too.
- CocoaPods is not supported.
- **Tools**: once the package is added, use its own; before that, the release archive's `bin/` folder. The package's (`generate_keys`, `generate_appcast`, `sign_update`, `BinaryDelta`) are in `SourcePackages/artifacts/sparkle/Sparkle/bin/` inside the project's DerivedData.

## Sparkle's licence

Sparkle's `LICENSE` (MIT, plus the licences of the code it includes) must ship with the app, and the package's framework carries no licence file. Do not read it from the package's folders during the build: their path changes under `xcodebuild archive`, and a sandboxed script phase (`ENABLE_USER_SCRIPT_SANDBOXING = YES`, as in Xcode's templates) may only touch the files it declares. So:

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

**Generated Info.plist** (`GENERATE_INFOPLIST_FILE = YES`, as in Xcode's templates): Xcode only takes Apple's own keys from build settings. `INFOPLIST_KEY_SUFeedURL` builds without a warning and the key never reaches the app. Put Sparkle's keys in a small property list next to the project file (inside the target's folder it is also copied as a resource, with a warning), set `INFOPLIST_FILE` to it, and leave `GENERATE_INFOPLIST_FILE` on: Xcode merges both. Check the built app: `plutil -extract SUFeedURL raw App.app/Contents/Info.plist`.

If the user will create the EdDSA key later, add `SUPublicEDKey` as an empty string. Sparkle then refuses to start ("The EdDSA public key is not valid"), so an app without its key is noticed at the first launch. With the key missing altogether, a code-signed app with an HTTPS feed does start: it only logs an error and accepts updates on Apple's code signature alone, which Sparkle has deprecated (`SPUUpdater.m`).

`CFBundleVersion` must increase with every release and be numeric (`x`, `x.y`, or `x.y.z`); Sparkle compares it with `sparkle:version`. Custom version comparators are deprecated. Use `CFBundleShortVersionString` for the human-readable version.

### Choosing the update policy

Apple sets no update policy for apps distributed with Developer ID (App Review's rule 2.4.5 is for the Mac App Store). The policy is the user's choice among Sparkle's options, asked in step 2:

| Decision | Options (Info.plist) |
|---|---|
| Automatic checks | Sparkle asks the person on the second launch (default; `SUPromptUserOnFirstLaunch = YES` asks on the first). Since Sparkle 2.4 the same prompt offers automatic download, preset from `SUAutomaticallyUpdate`. Or on from the first launch without asking (`SUEnableAutomaticChecks = YES`), or off (`NO`). |
| Installing | The person may turn on automatic download and install (default). Or always ask (`SUAllowsAutomaticUpdates = NO`). Or download on its own and install on quit (`SUAutomaticallyUpdate = YES`), with ["Restart to Update"](waiting-updates.md#downloading-on-its-own-and-restart-to-update) if the user wants it. |
| Settings | Two toggles, or one switch for both, and "Check Now" (see Settings UI). |

Policy keys (set only when the user's decision differs from the default; runtime APIs are for user changes, not defaults):

| Key | Default and meaning |
|---|---|
| `SUEnableAutomaticChecks` | Unset: Sparkle asks on the second launch. `YES`/`NO`: scheduled checks on or off without asking. |
| `SUPromptUserOnFirstLaunch` | `NO`. `YES` asks on first launch; requires `SUEnableAutomaticChecks` to be unset. |
| `SUScheduledCheckInterval` | `86400` seconds; minimum 1 hour. |
| `SUAutomaticallyUpdate` | `NO`. `YES` downloads and installs silently by default; the user is still asked when authorization is needed or, unless the delegate takes over the install, after `SUScheduledImpatientCheckInterval`. |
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

Choose `Toggle` labels that say what happens: with downloads on, an update is downloaded in the background and installed when the app quits.

## Delegate hooks worth knowing

`SPUUpdaterDelegate`, only when the app needs them (Objective-C selectors; check the generated Swift interface for the Swift names):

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
- An app below 2.11.2 lacks published security fixes. Name those that apply, from Sparkle's security advisories:
  - up to 2.11.1: another local process can become root through the installer, when Sparkle's helpers have no Team ID (ad-hoc signed or unsigned) and the update needs an administrator password (GHSA-x8vx-9cjg-vr2f);
  - up to 2.11.0: memory-safety errors when applying delta updates (GHSA-gp69-q8j4-86h7);
  - up to 2.10.1: a sandbox escape in sandboxed apps (GHSA-rw5q-p75w-q253);
  - below 2.9.6: local privilege escalations.
- When raising Sparkle's version, read the Upgrading page for each minor version crossed. Change the exact pin, replace the committed Sparkle `LICENSE` with the new version's, and use the new version's tools in the same change. For 2.11: add `SURequireFeedBundleIdentifier` if the feed is signed, sign the feed if the app takes `.pkg` updates or enables JavaScript in release notes, and check that no sandboxed app updates another app. 2.11.2 changes no key or API.
- An existing integration that ships no Sparkle licence gets one as in "Sparkle's licence".

## Local development

Hardened Runtime enables library validation, so an ad-hoc signed debug build may fail to load Sparkle. Sign debug builds with `Apple Development`, or disable library validation for Debug only. This does not affect Developer ID builds.

So that a development build does not check for updates on its own, pass `-SUEnableAutomaticChecks NO` as a launch argument (the scheme's Run › Arguments), as `SPUUpdater.h` says for testing environments. It applies only to that run and changes none of the person's settings. Do not compile Sparkle out with `#if DEBUG` or set `automaticallyChecksForUpdates` in code: the build you test should run the same update code you ship, and "Check for Updates…" still works for testing.

Sources:
- https://sparkle-project.org/documentation/ and its customization, programmatic-setup, preferences-ui, sandboxing, bundles, and upgrading pages
- Sparkle 2.11.2 headers: `SPUUpdater.h`, `SPUStandardUpdaterController.h`, `SPUUpdaterDelegate.h`
- https://github.com/sparkle-project/Sparkle/blob/2.11.2/LICENSE
- https://github.com/sparkle-project/Sparkle/security/advisories
- `xcrun xcodeproj pkg add --help`, `xcrun xcodeproj target phase add-script --help`, `xcrun xcprojformatter --help` (Xcode 27)
- https://developer.apple.com/documentation/xcode/adding-package-dependencies-to-your-app
- https://developer.apple.com/documentation/bundleresources/information-property-list
- https://developer.apple.com/documentation/observation
- https://developer.apple.com/documentation/swiftui/state
