# Testing and troubleshooting updates

## Contents

- Local test before publishing
- Test plan
- Resetting state
- Where to look when it fails

## Local test before publishing

Test the update path on this Mac before anything is uploaded: two builds of the app, a local appcast served on `localhost`, and the installed build's feed pointed there through its user defaults. Ask before each state-changing step (building, writing defaults, starting the server). It does not replace the release test below: local builds are not notarized or quarantined and the feed is plain HTTP, so the real update from a genuine older notarized build is still required before release.

Why it works, and when it does not:
- Sparkle reads `SUFeedURL` from the app's user defaults before `Info.plist` (2.11.1 `SUHost` `objectForKey:ofClass:`). The delegate's `feedURLString(for:)` wins over both: if the app implements it, this override does not apply; ask the user how the app chooses a test feed instead of changing code. If the app sets `SUDefaultsDomain`, write the keys in that domain.
- App Transport Security allows plain HTTP to unqualified host names such as `localhost` by default, but not to IP addresses (Apple's `NSAllowsLocalNetworking` page). Use `http://localhost:PORT`, never `127.0.0.1`, and add no ATS key to the app for this test. Sparkle only logs a warning for a feed that is not HTTPS when the app has an EdDSA key.
- A sandboxed app reads its defaults from its container and reaches the network only with `com.apple.security.network.client` or Sparkle's downloader service: confirm in Console.app that the check went to `localhost` before trusting a result.

Steps (`BUNDLE_ID`, `ACCOUNT`, `PORT`, `APPCAST_NAME`, `N` are this app's; tools from the package's `bin/` folder):

1. **Record the current defaults**: `defaults read BUNDLE_ID` and note the values of every key the test changes (`SUFeedURL`, `SULastCheckTime`, `SUEnableAutomaticChecks`, `SUAutomaticallyUpdate`, `SUSkippedVersion`, the reminders' notified-version key), so cleanup restores them. The test builds share the bundle identifier and defaults with any installed copy of the app: quit it first, and never install over it.
2. **Key**: sign with a throwaway key, never the real one: an archive signed with the real key is an update every installed copy would accept. Create it as a file, not in the Keychain, in a new folder that is neither in the repository nor served (`TEST_KEY` below is its path):

   ```sh
   cat > make-test-key.swift <<'EOF'
   import CryptoKit
   import Foundation
   let key = Curve25519.Signing.PrivateKey()
   try key.rawRepresentation.base64EncodedString().write(toFile: CommandLine.arguments[1], atomically: true, encoding: .utf8)
   print(key.publicKey.rawRepresentation.base64EncodedString())
   EOF
   xcrun swift make-test-key.swift TEST_KEY   # prints TEST_PUBLIC_KEY
   ```

   Separately, check the real key without using it: `generate_keys --account ACCOUNT -p` must print the project's `SUPublicEDKey`.
3. **Two builds** from the same source and configuration, signed the same way (the same team's identity; Debug ad-hoc builds may not load Sparkle), differing only in `CURRENT_PROJECT_VERSION` (= `CFBundleVersion`): N and a greater N+1. For example `xcodebuild -scheme SCHEME -configuration Release CURRENT_PROJECT_VERSION=N -derivedDataPath build/N build` and the same with `N+1`. In both built apps, never in the project, put the throwaway public key and sign the app again with the same identity:

   ```sh
   plutil -replace SUPublicEDKey -string TEST_PUBLIC_KEY App.app/Contents/Info.plist
   codesign -f -s IDENTITY --preserve-metadata=identifier,entitlements,flags App.app
   ```

   Copy build N to a writable test folder (not a read-only volume, not over the user's installed copy).
4. **Appcast**: zip build N+1 into an empty folder and generate the appcast there. Name it like the file in the app's `SUFeedURL` (`generate_appcast` takes that name from the app), or pass `-o`:

   ```sh
   mkdir -p local-updates
   ditto -c -k --sequesterRsrc --keepParent build/N+1/Build/Products/Release/App.app local-updates/App-N+1.zip
   generate_appcast --ed-key-file TEST_KEY --download-url-prefix http://localhost:PORT/ local-updates
   ```

   Check the item: `sparkle:version` = N+1, the `http://localhost:PORT/` URL, `sparkle:edSignature` (and, with `SURequireSignedFeed`, the feed's signature and the app's `sparkle:bundleIdentifier`).
5. **Serve and point**: in the background, `python3 -m http.server PORT --bind localhost --directory local-updates` (any static server on `localhost` will do), then `defaults write BUNDLE_ID SUFeedURL http://localhost:PORT/APPCAST_NAME.xml`. Keep automatic downloads off (`defaults write BUNDLE_ID SUAutomaticallyUpdate -bool NO`), as Sparkle's gentle-reminders page suggests, except in the "Downloaded on its own" checks.

Checks, each on a fresh copy of build N unless stated (installing replaces it; copy it again from `build/N`):
- **Update N → N+1**: "Check for Updates…" shows N+1 with its release notes; installing relaunches the app as N+1 (its About window, or `plutil -extract CFBundleVersion raw PATH/App.app/Contents/Info.plist`).
- **Up to date**: on N+1, "Check for Updates…" says it is up to date.
- **Tampered archive refused**: keep a copy of the zip, change one byte of the served zip after `generate_appcast` (`printf X | dd of=local-updates/App-N+1.zip bs=1 seek=2000 conv=notrunc`), and check again from N: Sparkle refuses the update (signature error in Console) and installs nothing. Restore the copy.
- **Tampered appcast refused** (only with `SURequireSignedFeed`): keep a copy of the appcast, change one character of the served appcast's text: Sparkle refuses the feed. Without signed feeds this check does not apply (only archives are signed). Restore the copy. Never undo the change by running `generate_appcast` again: it keeps what the existing appcast holds, the changed text included, and signs it again, so the tampered feed would pass.
- **Sparkle shows it itself**: `defaults delete BUNDLE_ID SULastCheckTime`, launch, and stay in the app: the check at launch is in immediate focus, so Sparkle's alert appears and the app adds no reminder and no notification.
- **Downloaded on its own** (only if the policy downloads updates automatically): automatic checks and downloads on (`defaults write BUNDLE_ID SUAutomaticallyUpdate -bool YES`), `defaults delete BUNDLE_ID SULastCheckTime`, and launch build N. No window appears while N+1 downloads. With "Restart to Update", the app menu and the status item's menu show it with N+1's version: choosing it relaunches the app as N+1 with no window. On a fresh copy of N, quit instead: the next launch is N+1. Then, each on a fresh copy of N:
  - **Quitting cancelled** (only if the app can cancel it, for example with unsaved changes): choose "Restart to Update" and cancel. The app stays open as N with the item still there, and choosing it again installs N+1.
  - **Tampered archive**: with one byte of the served zip changed as above, no window and no "Restart to Update" appear, Console shows the signature error, and after quitting the next launch is still N. Restore the copy.
- **Gentle reminders**: automatic checks on (`defaults write BUNDLE_ID SUEnableAutomaticChecks -bool YES` if the app leaves them to the user), `defaults write BUNDLE_ID SULastCheckTime -date "$(date -v-1d -v+30S)"` (for the default one-day interval; with the app's own `SUScheduledCheckInterval`, go back that long instead of one day), launch, and switch to another app: about 30 s later the reminders from item 10 of the test plan appear, with no Sparkle alert behind other windows. Repeat in each Dock state the app has (with a Dock icon: no notification; without one: one notification; losing the Dock icon while the update waits: the notification then, if the app calls `appDidBecomeDockless()`). Relaunch with the same `SULastCheckTime` setup: no second notification for N+1. Then delete the notified-version key, turn notifications off for the app (System Settings › Notifications, or the app's own switch), and repeat: no notification is posted and N+1 is not marked as notified, so it is notified once they are on again.
- **Old notification** (only with the update notification): leave the one for N+1 in Notification Center and install N+1 by quitting or by hand. Launching N+1 removes it. For the case where it is opened first, post it again on N, quit, replace the app with N+1, and click it: the app opens without checking for updates.

Cleanup, always, also after a failed test:

```sh
defaults delete BUNDLE_ID SUFeedURL
defaults delete BUNDLE_ID SULastCheckTime
defaults delete BUNDLE_ID SUSkippedVersion                 # if a test skipped N+1
defaults delete BUNDLE_ID UpdateRemindersNotifiedVersion   # the reminders' notified-version key, or the app's own
```

Delete or restore every other key the test wrote (`SUEnableAutomaticChecks`, `SUAutomaticallyUpdate`) to the values recorded in step 1, stop the server, remove delivered test notifications, and delete the test builds, `local-updates`, and the throwaway key. Never upload anything from `local-updates`: when the Developer ID signature matches, Sparkle accepts an update that changes the EdDSA key, so installed copies could take the test build and from then on trust the throwaway key.

## Test plan

Run these on the Developer ID signed, notarized build, not on a debug build: some signing policies only apply to notarized code.

1. **Real update**: install a genuine older signed and notarized build, then update to the new release. Deltas only apply when the installed app matches the original bytes.
2. **Quick check with the new Sparkle**: temporarily lower `CFBundleVersion` in a local build so it sees the published release. Do not ship that build.
3. **Manual check**: "Check for Updates…" finds the update, shows release notes, installs, and relaunches.
4. **No update**: on the newest version, the manual check says it is up to date.
5. **Permission to check**: with `SUEnableAutomaticChecks` unset, Sparkle asks on the second launch (on the first with `SUPromptUserOnFirstLaunch`), and the prompt offers automatic download preset from `SUAutomaticallyUpdate`. With `SUEnableAutomaticChecks` set, it never asks. The settings controls show what the person chose.
6. **Scheduled check and persistence**: the "Automatically check" setting survives relaunch and a check runs when due.
7. **Automatic download policy**: matches what the user chose (silent install on quit, or always ask).
8. **Authorization**: `sudo chown root /Applications/MyApp.app` makes the install need an administrator password. Restore ownership after the test.
9. **Gatekeeper and translocation**: first launch from a DMG or Downloads folder. Sparkle does not update apps running from a read-only volume or a translocated path, and by default does not tell the user.
10. **Gentle reminders**: with `SULastCheckTime` set so a check runs about 30 s after launch and another app in front, a scheduled update shows "Update Available: VERSION…" in the status item's menu and the "Update Available" toolbar item in an open window, without an alert behind other windows or any Dock icon, Dock badge, or status-item mark. A check Sparkle shows itself (user-initiated, or scheduled in immediate focus, as right after launch) shows only Sparkle's alert, with no reminder and no notification. If notifications are allowed, one notification appears only when the app has no Dock icon at the moment the update is found (or when it loses the icon while the update waits, for an app whose Dock icon comes and goes), and never again for the same version; with notifications off (system or the app's own switch) none is posted and the version is not marked as notified. Choosing any reminder opens Sparkle's window in focus; attending to the update (bringing the alert into focus, installing, skipping, dismissing) clears them all, including the delivered notification. "Check for Updates…" works from the status item's menu, and from the app menu while the app has a Dock icon.
11. **Licence**: the built app contains Sparkle's licence of the pinned version (`Contents/Resources/Sparkle-LICENSE.txt`, or the name the project chose), identical to the committed file, and the app shows it where it lists third-party licences. An archive built with `xcodebuild archive` has it too.
12. **Downloaded on its own** (only with automatic downloads): a scheduled check downloads the update with no window. With "Restart to Update", the app menu and the status item's menu show "Restart to Update to APP VERSION…" in place of "Check for Updates…"; choosing it relaunches the app as the new version with no window. Repeat and quit instead: the next launch is the new version. A critical update is offered as soon as it is downloaded, never as "Restart to Update": by the app's reminders ("Update Available: VERSION…"), or by Sparkle's alert if the app has none or the download ends within about 3 seconds of launch. Turn automatic downloads off and relaunch: nothing is downloaded on its own, and "Check for Updates…" still works.

## Resetting state

Use `defaults`; never edit the plist in `~/Library/Preferences` directly (macOS caches it).

```sh
defaults delete BUNDLE_ID SULastCheckTime          # check right away on next launch
defaults write BUNDLE_ID SULastCheckTime -date "$(date -v-1d -v+30S)"   # check about 30 s after launch (1-day interval)
defaults delete BUNDLE_ID SUEnableAutomaticChecks  # ask for permission again
defaults delete BUNDLE_ID SUAutomaticallyUpdate
defaults delete BUNDLE_ID SUSendProfileInfo
defaults delete BUNDLE_ID UpdateRemindersNotifiedVersion   # notify about the same version again
```

## Where to look when it fails

- **Console.app**: Sparkle logs every step of the update; filter by the app name or "Sparkle".
- **Notary log**: `xcrun notarytool log SUBMISSION_ID --keychain-profile PROFILE_NAME notary-log.json`.
- **Signature**: `codesign --verify --deep --strict --verbose=2 MyApp.app` and `spctl --assess --type exec -vvv MyApp.app` on the downloaded copy.
- **Appcast**: fetch the published URL and compare `sparkle:version`, `length`, and `sparkle:edSignature` with `sign_update` output for the uploaded file.
- **Sandboxed app cannot install**: check `SUEnableInstallerLauncherService` and the `-spks`/`-spki` entitlement. If Xcode cannot attach, disable "Debug XPC services used by app".
- **Debug build cannot load Sparkle**: library validation with an ad-hoc signature; sign Debug with `Apple Development`.

| Symptom | Likely cause |
|---|---|
| Signature validation error in Console | Archive changed after `generate_appcast`, wrong key, or a different `--account`. |
| "Unable to Check For Updates" at launch, "Check for Updates…" disabled | `SUPublicEDKey` is empty or not a valid key, or a security key lacks its prerequisite (see the `Info.plist` security keys in [sparkle-integration.md](sparkle-integration.md#infoplist-keys)); Console names it. |
| "An error occurred while parsing the update feed" although the XML is valid | With `SURequireFeedBundleIdentifier`, the channel has no `sparkle:bundleIdentifier` equal to the app's (generated with tools older than 2.11, or another app's feed); or a `.pkg` update with `SUAllowsPackageUpdates = NO`. |
| "Restart to Update" does nothing | The update cycle ended with an error and the app kept the old block: forget it in `updater(_:didFinishUpdateCycleFor:error:)`. |
| The "Update automatically" switch is on but nothing downloads | The switch reads only `automaticallyChecksForUpdates`; the checkbox in Sparkle's alert turned downloads off. |
| A notification about an installed version starts an update check | The app neither withdraws it at launch nor compares its version when it is opened. |
| Update never offered | `sparkle:version` not greater than the installed `CFBundleVersion`, OS or hardware requirement not met, wrong channel, or phased rollout group not reached yet. |
| Offered again after installing | The new build's `CFBundleVersion` does not match `sparkle:version`. |
| Gatekeeper rejects the updated app | Not notarized, ticket not stapled in the ZIP/DMG, or the archive lost symlinks. |
| Local test still checks the published feed | `SUFeedURL` written to the wrong domain (`SUDefaultsDomain`, a sandboxed app's container), or the app chooses its feed in `feedURLString(for:)`. |
| Local test cannot reach the server | The feed uses `127.0.0.1` (ATS blocks IP addresses by default), the server is not bound to `localhost`, or a sandboxed app lacks network access. |
| App reminder and Sparkle's alert both appear | The delegate decides with `state.userInitiated`, not `handleShowingUpdate`. |
| An update found while notifications were off is never notified | The notified version is stored before the notification was accepted by the system. |
| App quits at launch with `Library not loaded: @rpath/Sparkle.framework` | The target's Runpath Search Paths lack `@executable_path/../Frameworks`. |
| Licence phase fails with "Permission denied" on the second build | The script copies with `cp` instead of `cp -f`; the package's `LICENSE` is read-only. |
| Delta always falls back to the full download | Installed app differs from the original release (modified, stripped localizations, re-signed). |

Keep Sparkle's `.dSYM` files with each release to symbolicate crashes.

Sources:
- https://sparkle-project.org/documentation/#6-test-sparkle-out
- https://sparkle-project.org/documentation/publishing/
- https://sparkle-project.org/documentation/app-transport-security/
- Sparkle 2.11.1 `SPUUpdater.m` (`retrieveFeedURL:`) and `SUHost.m` (`objectForKey:ofClass:`): user defaults before `Info.plist`, the delegate first
- `generate_appcast -h` (Sparkle 2.11.1): `--account`, `--ed-key-file`, `--download-url-prefix`, `-o`
- Sparkle 2.11.1 `SPUUpdaterDelegate.h` (`updater:willInstallUpdateOnQuit:immediateInstallationBlock:`) and `SPUUpdaterSettings.m` (`setAutomaticallyDownloadsUpdates:`)
- https://developer.apple.com/documentation/bundleresources/information-property-list/nsapptransportsecurity/nsallowslocalnetworking
- https://sparkle-project.org/documentation/custom-user-interfaces
- https://sparkle-project.org/documentation/gentle-reminders
- https://sparkle-project.org/documentation/preferences-ui/
- https://developer.apple.com/documentation/xcode/packaging-mac-software-for-distribution
