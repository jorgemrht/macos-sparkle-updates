---
name: macos-sparkle-updates
description: Adds Sparkle 2 in-app updates to Mac apps distributed outside the Mac App Store, then signs, notarizes, and publishes each release with an EdDSA-signed appcast and tests the update. Use when adding Sparkle or a "Check for Updates" command to a SwiftUI, AppKit, menu bar, sandboxed, or Catalyst app; setting up automatic updates, Developer ID signing, Hardened Runtime, notarization with notarytool, EdDSA keys, or signed appcasts; publishing critical, beta, or phased releases, on your own server or GitHub Releases; or auditing and debugging a Sparkle release workflow. Requires macOS 27+, Xcode 27+, Swift 6.4+, and a macOS 27 deployment target.
compatibility: Requires macOS 27 or later, Xcode 27.0 or later, and Swift 6.4 or later, and an app built from an Xcode project in the Swift 6 language mode with a macOS 27.0 or later deployment target. Sparkle's latest stable release, 2.11.2 or later, never a beta.
license: MIT
metadata:
  version: "1.2.0"
  author: Jorgemrht
---

# macOS Sparkle Updates

Build a secure, repeatable Sparkle 2 update path for a macOS app distributed with Developer ID. Keep changes small, follow the current Apple and Sparkle documentation, and preserve the project's architecture and release choices.

## Requirements

| What | Minimum |
|---|---|
| This Mac | **macOS 27**, **Xcode 27.0**, **Swift 6.4** |
| The app | Built from an Xcode project or workspace, with a **macOS 27.0** deployment target |
| The target that owns updates | Swift 6 language mode (`SWIFT_VERSION = 6`; Xcode's template leaves 5), `SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor`, `SWIFT_APPROACHABLE_CONCURRENCY = YES` |
| Sparkle | Its latest stable release, **2.11.2** or later, never a beta |

If anything is below this, the skill cannot be used: name each failing item with the value found and the value required, and stop. Offer no alternative: no older macOS, Xcode, or Swift, no `#available` fallbacks, no build without Xcode, no Sparkle 1 or DSA keys. Two things are not a reason to stop: an app on an older Sparkle 2 (step 2 asks about raising it), and settings the user agrees to change (language mode and default isolation are their decision).

## Ground rules

- Never ask the user to paste a password, token, or private key into chat, and never put one in source, scripts, command arguments, logs, or the repository. Secrets live in Keychain, in a file the user manages, or in the CI secret store.
- Never fabricate certificates, keys, URLs, versions, or a successful notarization. If something is missing, stop and say exactly what is needed.
- Never create or replace a Sparkle EdDSA key or a Developer ID certificate silently.
- Ask before every state-changing step: creating a key, signing, notarizing, uploading, and editing the project unless the user already asked for that edit.
- Never move update ownership into a helper, login item, extension, or background process without explicit approval.
- If this Mac disagrees with this skill (an option missing from a tool's `--help`, a method missing from the installed headers), trust the tool, and say so in the report. For anything not covered here, use the official documentation at the end and name the page.

Four systems, easily confused:

| System | Signs or proves | Credential |
|---|---|---|
| Developer ID | The app, DMG, or installer | `Developer ID Application` certificate in Keychain |
| Apple notarization | That Apple scanned the submission; returns a ticket to staple | `notarytool` Keychain profile |
| Sparkle EdDSA | Update archives and, when enabled, the appcast and release notes | Private key in Keychain; only the public key ships in the app |
| HTTPS hosting | Delivery of the archive and appcast | The user's own; never handled in chat |

## Workflow

Copy this checklist and track progress. If the user asks for only part of it (an audit, only step 4), do that part and report what remains.

```
- [ ] 1. Inspect the project
- [ ] 2. Resolve release inputs and show the preflight table
- [ ] 3. Set up credentials and keys (only what is missing)
- [ ] 4. Integrate and configure Sparkle
- [ ] 5. Build, sign, notarize, and staple the release
- [ ] 6. Generate and publish the appcast
- [ ] 7. Validate the update path and report
```

### 1. Inspect the project

First check the environment, and stop if anything is below the requirements:

```sh
sw_vers -productVersion && xcodebuild -version && xcrun swift --version
xcodebuild -showBuildSettings -scheme SCHEME -configuration Release | grep -E \
  ' (MACOSX_DEPLOYMENT_TARGET|SWIFT_VERSION|SWIFT_DEFAULT_ACTOR_ISOLATION|SWIFT_APPROACHABLE_CONCURRENCY|LD_RUNPATH_SEARCH_PATHS|GENERATE_INFOPLIST_FILE|INFOPLIST_FILE) ='
```

Then read the repository instructions and find out:

- **Type of app**: regular, menu bar (`LSUIElement`), with a status item, Mac Catalyst, plug-in; and whether it has the App Sandbox entitlement.
- **Dock icon**: always there, never (`LSUIElement`, or `setActivationPolicy(.accessory)` at launch), or one that comes and goes (`setActivationPolicy` called while the app runs). Only the last two can have an update notification.
- **Notifications**: whether the app already uses them (`UNUserNotificationCenter`, a helper, `requestAuthorization`).
- **Project format**: Xcode 27's JSON `project.xcproj` or the classic `project.pbxproj`, and whether the repository runs `xcprojformatter`.
- **Existing updater**: Sparkle 2's version, `setFeedURL`, re-signing scripts. `SUUpdater` or DSA keys mean Sparkle 1: stop.
- **Release setup**: signing, Hardened Runtime, version and build number, `Info.plist` keys, any appcast, archives, hosting, and scripts.
- **The app's own habits**: how it owns its models, settings, localization, tests, and where it lists third-party licences, if anywhere.

### 2. Resolve release inputs

Discover values from the project and the machine before asking. For what is still missing, ask one focused question at a time:

- Exact `Developer ID Application` identity (`security find-identity -v -p codesigning`; report only names, and let the user choose if several match) and Team ID.
- Name of the `notarytool` Keychain profile.
- EdDSA Keychain account and its public key (`generate_keys -p` prints it and creates nothing).
- Version, and a numeric build number (`x`, `x.y`, or `x.y.z`) greater than every published one. DMG or ZIP ([release.md](references/release.md#package)).
- HTTPS addresses of the appcast, the archives, and the release notes, and where they are hosted. On GitHub Releases, read [github-releases.md](references/github-releases.md) before choosing `SUFeedURL`: it stays in every installed copy.
- For an app on Sparkle 2 below 2.11.2: say which security fixes it lacks ([list](references/sparkle-integration.md#existing-sparkle-setups)) and ask whether to raise the pin. On no, keep it, set none of the 2.11 keys if it is below 2.11, and report it.
- **Update policy**, one question at a time, with Sparkle's options ([details](references/sparkle-integration.md#choosing-the-update-policy)):
  - Automatic checks: Sparkle asks the person on the second launch (its default), on without asking, or off.
  - Installing: the person may turn on automatic install (Sparkle's default), always ask, or download on its own and install on quit, optionally with "Restart to Update" in the menus.
  - Settings shown: two toggles, or one switch for both, and "Check Now".
  - Channels, signed feeds, system profiling, if they matter to this app.
  - Update notification: only for an app that is without a Dock icon at least some of the time. If it has no notifications yet, say that this one makes the app ask its users for permission.
- Where Sparkle's licence is shown: the app's list of third-party licences or, if it has none, the place the user chooses.
- Release type, if not a plain update: critical, major, informational, phased, beta channel, new minimum macOS.

Before changing anything, show a preflight table with no secrets (`Stored in Keychain` or `User-managed file` instead), and stop on any `missing` or `ambiguous` item:

```
| Input               | Evidence                           | Status                                    |
|---------------------|------------------------------------|-------------------------------------------|
| Developer ID        | security find-identity (TEAMID)    | discovered                                |
| Notary profile      | user named it                      | secret: Stored in Keychain                |
| SUFeedURL           | not in Info.plist                  | missing                                   |
| Install policy      | no SU* policy keys in Info.plist   | ambiguous: ask                            |
| Update notification | no UNUserNotificationCenter in app | ambiguous: ask (adds a permission prompt) |
```

### 3. Set up credentials and keys

- **Developer ID certificate missing**: stop. The Account Holder (or an admin with access to cloud-managed Developer ID certificates) creates it in Xcode > Settings > Accounts > Manage Certificates. Never substitute `Apple Development`.
- **Notarization profile missing**: give the user the `notarytool store-credentials` command from [credentials.md](references/credentials.md) to run in their own terminal, and wait for them to confirm that validation succeeded.
- **EdDSA key, app already shipped with one**: `generate_keys -p` must print the same `SUPublicEDKey`. If not, stop: installed copies only accept updates signed by that key. The rules for changing it are in [keys-and-security.md](references/keys-and-security.md#rotating-keys).
- **No EdDSA key yet**: explain that it must be backed up and never lost, and ask where the backup goes (outside the repository) unless the user already said. After their yes, run `generate_keys` from Sparkle's latest stable release (`--account NAME` for separate keys per organization), write only the public key to the project, and export the backup with `generate_keys -x FILE` without opening it.

### 4. Integrate and configure Sparkle

Follow [sparkle-integration.md](references/sparkle-integration.md), and [waiting-updates.md](references/waiting-updates.md) too if the app has a status item, is ever without a Dock icon, or offers "Restart to Update". List the planned changes (package, `Info.plist` keys, entitlements, files) and wait for the user's yes, unless they already told you to edit the project. The decisions that go wrong most:

- **Package**: pinned to one exact version, linked only to the target that owns updates, added with `xcrun xcodeproj pkg add … --exact VERSION` (the route for a JSON project) or in Xcode.
- **Licence**: commit the pinned version's `LICENSE`, copy it into the app with a script phase, and show it in the app.
- **`Info.plist`**: `SUFeedURL`, `SUPublicEDKey`, and only the policy keys that differ from Sparkle's defaults. Xcode silently drops Sparkle's keys when they are set as `INFOPLIST_KEY_…`: they need a real property list.
- **No EdDSA key yet**: set `SUPublicEDKey` to an empty string and say so. Sparkle then does not start until it is filled in; with the key missing, a signed app would accept updates without EdDSA.
- **One updater**: a single long-lived `SPUStandardUpdaterController`, owned by the app (`SPUUpdater` with its own user driver only if the app truly needs its own update window). Sparkle holds its delegates weakly: retain them.
- **SwiftUI**: mirror Sparkle's KVO properties in one `@Observable` model owned with `@State`, never `ObservableObject` or Combine. "Check for Updates…" follows `canCheckForUpdates`, in the app menu and in any status item's menu.
- **Settings**: bind to the updater's properties and set them only when the user changes a control. Sparkle saves them: add no preference of your own.
- **Reminders**: show an update in the app's own UI only when Sparkle does not (`handleShowingUpdate` is `false`). Post at most one notification per version, only while there is no Dock icon, through the app's existing notifications if it has them. Never change the Dock icon or badge anything for an update.
- **"Restart to Update"**: return `true` from `updater(_:willInstallUpdateOnQuit:immediateInstallationBlock:)`, but `false` for a critical update, so that it is offered at once.
- **Signed feeds**: all three keys, `SUVerifyUpdateBeforeExtraction`, `SURequireSignedFeed`, and `SURequireFeedBundleIdentifier`.
- **Sandbox** keys and entitlements only in a sandboxed app.
- **Errors** in the product's UI stay generic: no URLs, paths, raw responses, or signing details.

### 5. Build, sign, notarize, and staple

Follow [release.md](references/release.md). Ask before signing and before submitting to Apple.

1. Set the version and raise the build number.
2. Archive and export with Developer ID, in Xcode or with `xcodebuild`. No `--deep` in signing flags.
3. Check the exported app: identity, Team ID, Hardened Runtime, timestamp, no `get-task-allow`, the right `SUPublicEDKey`, and `syspolicy_check notary-submission`.
4. Notarize with `notarytool submit --keychain-profile … --wait`. Require `Accepted`, and read the log even then. On `Invalid`, fix the cause and start again with a new build.
5. Staple: the DMG itself or, for a ZIP, the app, and then make the final ZIP from it. Only now check Gatekeeper: before notarization it rejects every app.

Never generate an appcast from an artifact that is rejected, unsigned, changed after signing, or not checked.

### 6. Generate and publish the appcast

1. Put the final archive and its release notes (same base name, `.md` or `.html`) in the updates folder, next to the previous archives.
2. Run `generate_appcast` and read its output: with the wrong key it only warns, exits with 0, and leaves the new version unsigned.
3. Critical, major, informational, phased, and beta releases need their option in that same run: it does nothing to a version already in the appcast ([appcast.md](references/appcast.md#release-types)).
4. With signed feeds, never edit the appcast or release notes afterwards. Running the tool again signs whatever the file holds, so first restore the last published copy if it was edited by hand.
5. Check the result with [`scripts/verify-release.swift`](scripts/verify-release.swift) before uploading. Ask, upload the archive, deltas, and notes, and the appcast last. Then run the script again on the public address ([how](references/release.md#publish-and-verify)).

### 7. Validate and report

- After integrating: build with the project's own settings, then launch the app once. A build that succeeds can still quit at launch with `Library not loaded`.
- Before publishing: run [`scripts/local-test.sh`](scripts/local-test.sh) ([how](references/testing.md#local-test-before-publishing)). It updates build N to N+1 on this Mac with a throwaway key and checks that tampered updates are refused.
- For the release: the [release test](references/testing.md#release-test), above all a real update from an older signed and notarized build.
- If two checks disagree, repeat them one at a time on a fresh copy, and report a conflict you cannot resolve.
- Confirm that no private key or credential entered the repository.
- Report the commands run and their results, what was published, what was skipped, and where the tools or the documentation differed from this skill. Do not call the release ready while a required check is missing.

## References

- [sparkle-integration.md](references/sparkle-integration.md): package, licence, `Info.plist` keys, updater code, settings, sandboxing, other app types, existing setups.
- [waiting-updates.md](references/waiting-updates.md): reminders, update notification, "Restart to Update".
- [credentials.md](references/credentials.md): `notarytool` profiles. [keys-and-security.md](references/keys-and-security.md): EdDSA backup and rotation, CI signing, signed feeds.
- [release.md](references/release.md): archive, package, notarize, staple, generate, publish. [github-releases.md](references/github-releases.md): hosting on GitHub.
- [appcast.md](references/appcast.md): item template, release types, release notes, deltas, `.pkg` updates.
- [testing.md](references/testing.md): local test, release test, troubleshooting.

Official documentation (check the current version before acting):

- Sparkle: https://sparkle-project.org/documentation/ and its sub-pages, and https://github.com/sparkle-project/Sparkle/releases
- Notarization: https://developer.apple.com/documentation/security/notarizing-macos-software-before-distribution
- Signing and packaging: https://developer.apple.com/documentation/xcode/creating-distribution-signed-code-for-the-mac and https://developer.apple.com/documentation/xcode/packaging-mac-software-for-distribution
- Hardened Runtime: https://developer.apple.com/documentation/security/hardened-runtime
- Developer ID certificates: https://developer.apple.com/help/account/certificates/create-developer-id-certificates/
