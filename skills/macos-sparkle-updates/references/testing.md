# Testing and troubleshooting updates

## Contents

- Local test before publishing
- What to look at in the app
- Release test
- Resetting state
- Where to look when it fails

## Local test before publishing

`scripts/local-test.sh`, in this skill's folder, tests the whole update on this Mac with nothing uploaded. From one built app it makes build N and N+1 with a throwaway EdDSA key and a feed at `http://localhost`, where it serves N+1. It never touches the project, the real key, or the user's own copy of the app; the test copies share that app's Sparkle settings, which `stop` puts back.

1. Build the app in Release, signed with `Apple Development` or ad-hoc. The script refuses Developer ID: installed copies could accept a test build with that signature.
2. Ask the user, and have them quit their own copy of the app until the test is over: both share the same settings. The copies are signed with the build's own identity.

   ```sh
   SKILL_FOLDER/scripts/local-test.sh start build/Release/App.app    # prints DIR
   SKILL_FOLDER/scripts/local-test.sh auto "DIR"
   ```

   `auto` needs no clicks: N becomes N+1 when it quits, a tampered archive is refused, and, with `SURequireSignedFeed`, a tampered feed too.
3. Look at what the app shows (next section), with `open "DIR" MODE`.
4. **Always, also after a failure**: `local-test.sh stop "DIR"`. Never upload anything from that folder.

It does not apply as it is when:
- the app chooses its feed in `feedURLString(for:)`, which wins over `SUFeedURL`: ask how the app selects a test feed;
- the app is sandboxed without `com.apple.security.network.client`, and Sparkle's downloader service is off;
- the app sets `SUAllowsAutomaticUpdates = NO`: skip `auto` and use `open DIR manual`.

App Transport Security allows plain HTTP to `localhost`, not to IP addresses such as `127.0.0.1`. Add no exception for this test. It does not replace the release test: these builds are neither notarized nor quarantined.

## What to look at in the app

Each `open` starts a fresh copy of build N. Check what the app has:

| Mode | What to do | What must happen |
|---|---|---|
| `manual` | "Check for Updates…", from the app menu and the status item's menu | Finds N+1 with its release notes, installs it, and relaunches. Again on N+1: "up to date". |
| `now` | Stay in the app | Sparkle's own alert, and no reminder or notification from the app |
| `soon` | Switch to another app and wait 30 s | The app's reminders, with no alert behind other windows, no Dock icon, and no badge. Choosing one opens Sparkle's window in focus, and attending to the update clears them all. |
| `soon`, with the update notification | In each Dock state the app has | With a Dock icon, none. Without one, exactly one, and none for the same version after relaunching. With notifications off, none, and the version is not stored as notified. |
| `download` | Wait, then open the menu | No window. With "Restart to Update", the item shows N+1 in place of "Check for Updates…" and relaunches as N+1. If quitting is cancelled, it still works afterwards. |

A notification left in Notification Center disappears when N+1 is launched, and opening an old one checks nothing. A critical update is never offered as "Restart to Update".

The app shows Sparkle's licence where it lists third-party licences, and the built app has the pinned version's file (`Contents/Resources/Sparkle-LICENSE.txt`), also in an `xcodebuild archive` build.

## Release test

On the Developer ID signed, notarized build: some rules apply only to notarized code.

1. **Real update**: install a genuine older signed and notarized build, then update it to the new release. Deltas apply only when the installed app matches the original bytes.
2. **Permission to check**: with `SUEnableAutomaticChecks` unset, Sparkle asks on the second launch (on the first with `SUPromptUserOnFirstLaunch`). With it set, never. The settings show what the person chose, also after relaunching.
3. **Install policy**: silent on quit, or always asking, as the user chose.
4. **Administrator password**: `sudo chown root /Applications/MyApp.app` makes the install ask for one. The user runs it, and restores the owner afterwards.
5. **First launch from a DMG or the Downloads folder**: Sparkle does not update an app that runs from a read-only volume or a translocated path. "Check for Updates…" says so; a scheduled check only stops, with nothing on screen.

## Resetting state

Use `defaults`; never edit the plist in `~/Library/Preferences` (macOS caches it). `BUNDLE_ID` is the app's `SUDefaultsDomain` if it sets one.

```sh
defaults delete BUNDLE_ID SULastCheckTime                  # check right away on next launch
defaults delete BUNDLE_ID SUEnableAutomaticChecks          # ask for permission again
defaults delete BUNDLE_ID SUAutomaticallyUpdate
defaults delete BUNDLE_ID SUSkippedVersion
defaults delete BUNDLE_ID UpdateRemindersNotifiedVersion   # notify about the same version again
```

## Where to look when it fails

- **Console.app**: Sparkle logs every step of the update; filter by the app name or "Sparkle".
- **The published release**: `scripts/verify-release.swift` ([release.md](release.md#publish-and-verify)) says which part is wrong.
- **Notary log**: `xcrun notarytool log SUBMISSION_ID --keychain-profile PROFILE_NAME notary-log.json`.
- **Signature**: `codesign --verify --deep --strict --verbose=2 MyApp.app` and `spctl --assess --type exec -vvv MyApp.app` on the downloaded copy.
- **Sandboxed app cannot install**: check `SUEnableInstallerLauncherService` and the `-spks`/`-spki` entitlement. If Xcode cannot attach, disable "Debug XPC services used by app".
- **Debug build cannot load Sparkle**: library validation with an ad-hoc signature; sign Debug with `Apple Development`.

| Symptom | Likely cause |
|---|---|
| Offered, then "improperly signed and could not be validated" | No `sparkle:edSignature` in the item (`generate_appcast` had another key or `--account`), or the archive changed afterwards. With automatic downloads it fails with nothing on screen. |
| "Unable to Check For Updates" at launch, "Check for Updates…" disabled | `SUPublicEDKey` is empty or not a valid key, or a security key lacks its prerequisite (see the `Info.plist` security keys in [sparkle-integration.md](sparkle-integration.md#infoplist-keys)); Console names it. |
| "An error occurred while parsing the update feed" although the XML is valid | With `SURequireFeedBundleIdentifier`, the channel has no `sparkle:bundleIdentifier` equal to the app's (generated with tools older than 2.11, or another app's feed); or a `.pkg` update with `SUAllowsPackageUpdates = NO`. |
| "Restart to Update" does nothing | The update cycle ended with an error and the app kept the old block: forget it in `updater(_:didFinishUpdateCycleFor:error:)`. |
| The "Update automatically" switch is on but nothing downloads | The switch reads only `automaticallyChecksForUpdates`; the checkbox in Sparkle's alert turned downloads off. |
| A notification about an installed version starts an update check | The app neither withdraws it at launch nor compares its version when it is opened. |
| Update never offered | `sparkle:version` not greater than the installed `CFBundleVersion`, OS or hardware requirement not met, wrong channel, or phased rollout group not reached yet. |
| Offered again after installing | The new build's `CFBundleVersion` does not match `sparkle:version`. |
| Gatekeeper rejects the updated app | Not notarized, ticket not stapled in the ZIP/DMG, or the archive lost symlinks. |
| A beta reaches everyone | Published without `--channel`, or the option was added when its item already existed ([release.md](release.md#generate-the-appcast)). |
| `SUFeedURL` is set in the project but not in the built app | It was set as `INFOPLIST_KEY_SUFeedURL`, which Xcode drops ([sparkle-integration.md](sparkle-integration.md#infoplist-keys)). |
| Older versions stop finding updates after a release on GitHub | The item's address changed, or the latest release has no appcast ([github-releases.md](github-releases.md#traps)). |
| App reminder and Sparkle's alert both appear | The delegate decides with `state.userInitiated`, not `handleShowingUpdate`. |
| An update found while notifications were off is never notified | The notified version is stored before the notification was accepted by the system. |
| App quits at launch with `Library not loaded: @rpath/Sparkle.framework` | The target's Runpath Search Paths lack `@executable_path/../Frameworks`. |
| Licence phase fails with "Permission denied" on the second build | The script copies with `cp` instead of `cp -f`; the package's `LICENSE` is read-only. |
| Delta always falls back to the full download | Installed app differs from the original release (modified, stripped localizations, re-signed). |

Keep Sparkle's `.dSYM` files with each release to symbolicate crashes.

Sources:
- https://sparkle-project.org/documentation/#6-test-sparkle-out
- https://sparkle-project.org/documentation/gentle-reminders/
- https://sparkle-project.org/documentation/app-transport-security/
- https://developer.apple.com/documentation/bundleresources/information-property-list/nsapptransportsecurity/nsallowslocalnetworking
- Sparkle 2.11.2 source: `SPUUpdater.m` (`retrieveFeedURL:`: the delegate, then the defaults, then `Info.plist`), `SPUBasicUpdateDriver.m` (read-only and translocated apps)
