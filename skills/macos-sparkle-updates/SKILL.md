---
name: macos-sparkle-updates
description: Adds Sparkle 2 in-app updates to Mac apps distributed outside the Mac App Store, then signs, notarizes, and publishes each release with an EdDSA-signed appcast and tests the update. Use when adding Sparkle or a "Check for Updates" command to a SwiftUI, AppKit, menu bar, sandboxed, or Catalyst app; setting up automatic updates, Developer ID signing, Hardened Runtime, notarization with notarytool, EdDSA keys, or signed appcasts; publishing critical, beta, or phased releases; or auditing and debugging a Sparkle release workflow. Requires macOS 27+, Xcode 27+, Swift 6.4+, and a macOS 27 deployment target.
compatibility: Requires macOS 27 or later, Xcode 27.0 or later, and Swift 6.4 or later, and an app built from an Xcode project in the Swift 6 language mode with a macOS 27.0 or later deployment target. Sparkle's latest stable release, 2.11.1 or later, never a beta.
license: MIT
metadata:
  version: "1.1.0"
  author: Jorgemrht
---

# macOS Sparkle Updates

Build a secure, repeatable Sparkle 2 update path for a macOS app distributed with Developer ID. Keep changes small, follow the current Apple and Sparkle documentation, and preserve the project's architecture and release choices.

## Requirements

This skill is built for one environment and requires it: a Mac on **macOS 27** or later, **Xcode 27.0** or later, **Swift 6.4** or later, and an app built from an Xcode project or workspace with a **macOS 27.0** or later deployment target. The target that owns updates builds in the Swift 6 language mode (`SWIFT_VERSION = 6`) with main-actor default isolation (`SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor`) and Approachable Concurrency (`SWIFT_APPROACHABLE_CONCURRENCY = YES`), as Xcode 27's app template sets except `SWIFT_VERSION`, which the template leaves at 5. Write for the newest macOS 27 APIs and Swift 6.4: no `#available` checks or fallbacks for anything older. Sparkle's latest stable release, 2.11.1 or later, only: never a beta or pre-release.

Without all of these, the skill cannot be used: say so, name the minimum it needs (macOS 27, Xcode 27.0, Swift 6.4, a macOS 27.0 deployment target, Sparkle 2.11.1 or later) and what was found, and stop. Offer no alternative: no older macOS, Xcode, or Swift, no build without Xcode, no Sparkle 1 or DSA keys. An app already on an older Sparkle 2 is not a reason to stop: step 2 asks about raising its version. Changing a target's language mode or default isolation is the user's decision.

## Ground rules

- Never ask the user to paste a password, app-specific password, token, API private key contents, Developer ID private key, or Sparkle EdDSA private key into chat.
- Never put a secret in source, scripts, command arguments, logs, environment dumps, or the repository. Secrets live in Keychain, in a file the user manages, or in the CI secret store.
- Never fabricate certificates, credentials, keys, URLs, versions, or a successful notarization. If something is missing, stop and say exactly what is needed.
- Never create or replace a Sparkle EdDSA key or a Developer ID certificate silently.
- Ask before every state-changing step: editing the project, creating a key, signing, notarizing, uploading.
- Never move update ownership into a helper, login item, extension, or background process without explicit approval.
- If what this Mac shows disagrees with this skill (an option that a tool's `--help` does not list, a method missing from the installed Sparkle's headers), trust the tool or header, tell the user, and note it in the report. For anything this skill does not cover, use the official documentation listed at the end and name the page.

Keep these systems distinct when explaining them:

| System | Signs or proves | Credential |
|---|---|---|
| Developer ID | The app, DMG, or installer | `Developer ID Application` (and `Developer ID Installer` only for `.pkg`) in Keychain |
| Apple notarization | That Apple scanned the submission; returns a ticket to staple | `notarytool` Keychain profile (app-specific password or App Store Connect API key) |
| Sparkle EdDSA | Update archives and, when enabled, the appcast and release notes | Private key in Keychain via `generate_keys`; only the public key ships in the app |
| HTTPS hosting | Delivery of the update archive and appcast | Whatever the user's host requires; never handled in chat |

## Workflow

Copy this checklist and track progress:

```
- [ ] 1. Inspect the project
- [ ] 2. Resolve release inputs and show the preflight table
- [ ] 3. Set up credentials and keys (only what is missing)
- [ ] 4. Integrate and configure Sparkle
- [ ] 5. Build, sign, notarize, and staple the release
- [ ] 6. Generate and publish the appcast
- [ ] 7. Validate the update path and report
```

The user may ask for only part of this (for example, an audit or only step 4). Do the requested steps and report what remains.

### 1. Inspect the project

First check the environment and stop if anything is below the requirements:

```sh
sw_vers -productVersion   # macOS 27.0 or later
xcodebuild -version       # Xcode 27.0 or later
xcrun swift --version     # Swift 6.4 or later
xcodebuild -showBuildSettings -scheme SCHEME -configuration Release \
  | grep -E ' (MACOSX_DEPLOYMENT_TARGET|SWIFT_VERSION|SWIFT_DEFAULT_ACTOR_ISOLATION|SWIFT_APPROACHABLE_CONCURRENCY) ='
```

If the app is not built from an Xcode project or workspace, or any value is below the requirements, report each failing item with its found and required value (for example "Swift 6.3.1 found, Swift 6.4 or later required"), say the skill cannot be used, and stop.

Then read the repository instructions and inspect:

- App targets, composition root, package manager, and whether the app has the App Sandbox entitlement.
- Project format: Xcode 27's JSON format (`App.xcodeproj/project.xcproj`) or the classic `project.pbxproj`, and, for JSON, whether the project is kept in canonical form with `xcprojformatter` (its scripts, hooks, or docs run it). This decides how the package and the licence phase are added in step 4.
- App type: regular Dock app, menu bar app (`LSUIElement`), app with a status item, Mac Catalyst, or plug-in or other non-app bundle. Each changes the integration.
- Dock icon, recorded as one of three kinds: always in the Dock (`.regular` for its whole life), never in the Dock (`LSUIElement = YES`, or `setActivationPolicy(.accessory)` at launch and never changed), or a Dock icon that comes and goes (`setActivationPolicy` called while the app runs, for example while a window is open or from a user setting). This decides the update notification in steps 2 and 4.
- Where the app lists third-party licences (an About window, Acknowledgements, a Settings pane, a credits file), if anywhere.
- Any existing Sparkle 2: version, `setFeedURL` calls, re-signing scripts. `SUUpdater` or DSA keys mean Sparkle 1 or DSA: stop (see Requirements).
- Signing settings, Hardened Runtime, Runpath Search Paths (`LD_RUNPATH_SEARCH_PATHS`), `Info.plist` keys, `MARKETING_VERSION` / `CURRENT_PROJECT_VERSION`, and release configuration.
- Any existing updater, settings UI, how the app owns its models, localization, background processes, and test conventions.
- Whether the app already uses user notifications: `UNUserNotificationCenter`, a notification helper, or a `requestAuthorization` call. This decides the update notification in steps 2 and 4.
- Any existing appcast, update archives, hosting layout, and release scripts or docs.

### 2. Resolve release inputs

Discover values from the project and the machine before asking. Classify each input as `discovered`, `missing`, `ambiguous`, or `secret`:

- Target, bundle identifier, deployment target, sandbox status, Hardened Runtime state.
- Team ID and exact `Developer ID Application` identity. Find it with `security find-identity -v -p codesigning`; report only the matching identity names, never key material. If several match, show them and let the user choose.
- Notarization method and `notarytool` Keychain profile name.
- Sparkle EdDSA Keychain account and the public key it maps to (`generate_keys -p` prints the existing public key without creating one).
- User-facing version (`CFBundleShortVersionString`), a numeric build number (`CFBundleVersion`: `x`, `x.y`, or `x.y.z`) greater than every published one, and the update archive format (DMG or ZIP; see [references/release.md](references/release.md#package)).
- Appcast URL, update archive download URL, and optional release-notes URL. All HTTPS.
- Sparkle version, when the app already has Sparkle 2 below 2.11.1: say which security fixes it lacks ([references/sparkle-integration.md](references/sparkle-integration.md#existing-sparkle-setups)) and ask whether to raise the pin. On no, keep it, set none of the 2.11 keys, and report it.
- Update policy, one question at a time, offering Sparkle's options (details in [references/sparkle-integration.md](references/sparkle-integration.md#choosing-the-update-policy)):
  - **Automatic checks**: Sparkle asks the person on the second launch (its default, and since 2.4 the same prompt offers automatic download), on from the first launch without asking, or off.
  - **Installing**: ask every time; let the person turn on automatic download and install (Sparkle's default); or download on its own and install on quit, optionally with "Restart to Update" in the app's menus.
  - **Settings**: which controls the app shows: "Automatically check for updates", "Automatically download and install updates", one switch for both, "Check Now".
  - Channels, signed feeds, and system profiling.
  - **Update notification**: an app always in the Dock gets none, and no question. For an app that is dockless at least some of the time, ask whether to add it. If the app already uses notifications, it goes through them with no new permission (and follows the app's own switch for that kind of notification, if it has one). If it does not, say that adding it makes the app ask its users for notification permission. On no, the reminder stays in the menu and the window.
- Where Sparkle's licence is shown: the app's existing list of third-party licences, or, if it has none, the place the user chooses.
- Release type when it is not a plain update: critical, major or paid upgrade, informational only, phased rollout, beta channel, new minimum macOS.

Ask one focused question at a time for anything still missing. Before changing anything, show a sanitized preflight table. Show secrets only as `Stored in Keychain` or `User-managed file`. Stop on any `missing` or `ambiguous` item.

```
| Input               | Evidence                           | Status                                    |
|---------------------|------------------------------------|-------------------------------------------|
| Developer ID        | security find-identity (TEAMID)    | discovered                                |
| Notary profile      | user named it                      | secret: Stored in Keychain                |
| SUFeedURL           | not in Info.plist                  | missing                                   |
| Install policy      | no SU* policy keys in Info.plist   | ambiguous: ask                            |
| Update notification | no UNUserNotificationCenter in app | ambiguous: ask (adds a permission prompt) |
| Sparkle licence     | no third-party licence list in app | ambiguous: ask where it is shown          |
```

### 3. Set up credentials and keys

- **Developer ID certificate missing**: stop. Tell the user to create or download `Developer ID Application` for the right team in Xcode > Settings > Accounts > Manage Certificates. Only the Account Holder (or an admin with cloud-managed Developer ID access) can create it. Never substitute `Apple Development`.
- **Notarization profile missing**: give the user the matching `notarytool store-credentials` command from [references/credentials.md](references/credentials.md) to run in their own terminal, then wait for them to confirm validation succeeded.
- **EdDSA key**: if the app already ships an `SUPublicEDKey`, confirm the matching private key is available (`generate_keys -p` must print the same public key). If it does not match, stop: shipped apps only accept updates signed by that key; explain the key-rotation rules in [references/keys-and-security.md](references/keys-and-security.md). If no key exists anywhere, explain that it must be backed up and never lost. Unless the user already said where the backup of the private key goes, ask for that path (outside the repository) before asking for approval or running `generate_keys`. Then get approval, run `generate_keys` from the release archive of Sparkle's latest stable release (add `--account <name>` to keep separate keys per organization), write only the public key to the project, and back the key up with `generate_keys -x <file>` to that path without opening the file.

### 4. Integrate and configure Sparkle

Follow [references/sparkle-integration.md](references/sparkle-integration.md) for package setup, `Info.plist` keys, the updater object, settings UI, menu bar apps, sandboxing, other app types, and existing setups. Before editing, list the planned changes (package, `Info.plist` keys, entitlements, files) and wait for the user's yes. Key decisions:

- Add the Sparkle 2 Swift package from `https://github.com/sparkle-project/Sparkle` to the target that owns updates, pinned to an exact version: Sparkle's latest stable release, 2.11.1 or later; keep an existing version pin unless the user agreed in step 2 to raise it. From the command line (any project format, and the route for a JSON project): `xcrun xcodeproj pkg add … --exact VERSION`, `xcrun xcodeproj pkg link Sparkle --package Sparkle --target TARGET`, then `xcrun xcprojformatter --update` only if the project uses it. In Xcode: File › Add Package Dependencies…. The target's Runpath Search Paths must include `@executable_path/../Frameworks`; add it if step 1 found it missing, or the app quits at launch.
- Ship Sparkle's licence: commit the pinned version's `LICENSE` into the repository, copy it into the app's resources with a Run Script phase that declares it as input and the copy as output (never read it from the package's checkout), and show it where the app lists third-party licences.
- Set `SUFeedURL` and `SUPublicEDKey`. If the user creates the EdDSA key later, set `SUPublicEDKey` to an empty string and say so: Sparkle does not start until it is filled in, while with the key missing a signed app would accept updates without EdDSA. Set policy keys explicitly only where the user's decision differs from Sparkle's default. With signed feeds, set all three keys: `SUVerifyUpdateBeforeExtraction`, `SURequireSignedFeed`, and `SURequireFeedBundleIdentifier`.
- Create one long-lived `SPUStandardUpdaterController` owned by the app (or `SPUUpdater` with a retained custom user driver when custom UI is genuinely required). Sparkle holds its delegates weakly: retain them.
- Bind a "Check for Updates…" command to `checkForUpdates` and disable it from `canCheckForUpdates`. In SwiftUI, mirror Sparkle's KVO properties in one `@Observable` model owned with `@State`; never `ObservableObject` or Combine.
- Settings controls (two toggles, or one switch for both, and "Check Now") read the updater's `automaticallyChecksForUpdates` / `automaticallyDownloadsUpdates` and set them only on user change. Sparkle persists them; do not add a second preference.
- If updates download on their own, Sparkle installs them on quit. For "Restart to Update", the updater delegate keeps the update and the block from `updater(_:willInstallUpdateOnQuit:immediateInstallationBlock:)`, returns `true` (`false` for a critical update, which is then offered at once: by Sparkle's alert or, outside immediate focus, by the app's own reminders), forgets both when the update cycle finishes, and the app shows "Restart to Update to APP VERSION…" where "Check for Updates…" is.
- When a scheduled check finds an update that Sparkle does not show itself (`handleShowingUpdate` is `false`; never decide with `state.userInitiated`), show it in the app's own UI (gentle reminders): "Update Available: VERSION…" in the status item's menu, an "Update Available" toolbar item in its windows, and one user notification per version only if the app has no Dock icon at that moment (`NSApp.activationPolicy()` read when the update is found; an app that loses its Dock icon later posts it then): only if the user said yes in step 2: through the app's existing notifications if it has them (no new permission, no second notification system), otherwise with a permission request. Mark a version as notified only after the system accepted the notification, and withdraw it when the user attends to the update, or at launch once its version is installed. Never bring the app into the Dock, badge the Dock, or mark the status item. The system may hide menu bar extras and notifications may be off (Apple's HIG, Sparkle): tell the user. Apps with a status item keep "Check for Updates…" in its menu.
- Only for sandboxed apps: apply the sandboxing keys and entitlements. Non-sandboxed apps must not set them.
- Keep update errors generic in product UI: no feed URLs, raw responses, paths, signing details, or credentials.

### 5. Build, sign, notarize, and staple

Follow [references/release.md](references/release.md). Ask before signing and before submitting to the notary service. In short:

1. Set the version and increase the build number.
2. Create an Xcode archive and export it with Developer ID (Xcode Organizer > Distribute App > Direct Distribution, or `xcodebuild archive` + `-exportArchive`). Do not add `--deep` to signing flags.
3. Verify the exported app: Developer ID authority, intended Team ID, Hardened Runtime, secure timestamp, no `get-task-allow`, and Gatekeeper acceptance.
4. Notarize with `notarytool submit --keychain-profile … --wait`. Require `Accepted`, and read the notary log even when accepted. On `Invalid`, read the log, fix the cause (Apple's "Resolving common notarization issues"), and repeat from item 2 with a new build; never resubmit the same artifact.
5. Staple. A ZIP cannot be stapled: staple the app, then create the final ZIP from the stapled app. A DMG (read-only `UDZO`, as Apple's packaging guide requires) is signed with Developer ID and stapled directly.

Never generate an appcast from an artifact that is rejected, unsigned, modified after signing, or not validated.

### 6. Generate and publish the appcast

1. Put the final update archive (and optional release notes with the same base name, `.html` or `.md`) in the updates folder Sparkle tooling uses. Keep previous update archives there so deltas can be generated.
2. Run `generate_appcast` on that folder. Check that the new item has the right `sparkle:version` (= `CFBundleVersion`), `sparkle:shortVersionString`, minimum system version, length, URL, and `sparkle:edSignature`, and, with signed feeds, that the channel has the app's `sparkle:bundleIdentifier`.
3. For critical, major, informational, phased, or channel releases, use the matching `generate_appcast` options or elements in [references/appcast.md](references/appcast.md). `.pkg` updates need a hand-written item.
4. If signed feeds are enabled, never edit the appcast or release notes after generation; change the inputs and run `generate_appcast` again. It keeps what the existing appcast already holds, hand edits included, and signs it all again: if the appcast was edited by hand, restore the last published copy before running it.
5. Ask before uploading. Upload the update archive, any `.delta` files, release notes, and the appcast last. Then confirm each public URL serves exactly the generated content.

Notarization (Apple) and publishing (the user's HTTPS server) are separate steps; a release needs both.

### 7. Validate and report

- Build the affected targets with the project's required warnings and concurrency settings, then launch the built app once and confirm it starts with Sparkle loaded (no `Library not loaded` error). A build that succeeds can still fail at launch.
- Verify the final artifact's signature, Gatekeeper assessment, and stapled ticket. For a DMG: its own signature and ticket, then Gatekeeper on the app inside it, mounted read-only.
- If two checks disagree (for example `codesign` passes but `spctl` rejects), re-run them one at a time on a fresh copy (for a DMG, mount it read-only at a new mount point). Report a conflict you cannot resolve; do not declare success or failure from one contradictory result.
- Validate the appcast XML, update archive length, EdDSA signature, URLs, and version mapping.
- Before publishing, run the local test in [references/testing.md](references/testing.md#local-test-before-publishing): builds N and N+1 carrying a throwaway EdDSA public key, N+1's archive signed with its private key (never the real one), a local appcast served on `localhost`, and the feed pointed there through the app's user defaults, cleaned up afterwards. It does not replace the release test.
- Run the test plan in [references/testing.md](references/testing.md): a real update from a genuine older signed and notarized build, the manual check, "no update available", scheduled-check persistence, the agreed automatic-download policy, and authorization. Use its troubleshooting table and Console.app logs when something fails.
- Confirm the updater lives only in the intended process and that no private key or credential entered the repository.
- Report commands run, results, what was published, what was skipped, and any point where the installed tools or the documentation differed from this skill, with the source. Do not claim the release is ready while required validation is incomplete.

## References

- [references/credentials.md](references/credentials.md): `notarytool` Keychain profiles and credential rules.
- [references/keys-and-security.md](references/keys-and-security.md): EdDSA key backup and rotation, CI signing, signed feeds.
- [references/sparkle-integration.md](references/sparkle-integration.md): package setup, Sparkle's licence, `Info.plist` keys, updater code, settings, menu bar apps, sandboxing, other app types, existing setups.
- [references/release.md](references/release.md): Xcode archive, verify, package (DMG or ZIP), notarize, staple, `generate_appcast`, publish.
- [references/appcast.md](references/appcast.md): item template, release types, release notes, signed feeds by hand, deltas, `.pkg` updates.
- [references/testing.md](references/testing.md): local test before publishing, test plan, resetting state, troubleshooting.

Official documentation (check the current version before acting):

- Sparkle: https://sparkle-project.org/documentation/ and its sub-pages (customization, publishing, sandboxing, programmatic setup, preferences UI, gentle reminders, delta and package updates, upgrading)
- Sparkle releases: https://github.com/sparkle-project/Sparkle/releases
- Notarization: https://developer.apple.com/documentation/security/notarizing-macos-software-before-distribution
- Command-line notarization: https://developer.apple.com/documentation/security/customizing-the-notarization-workflow
- Common notarization issues: https://developer.apple.com/documentation/security/resolving-common-notarization-issues
- Distribution signing: https://developer.apple.com/documentation/xcode/creating-distribution-signed-code-for-the-mac
- Packaging: https://developer.apple.com/documentation/xcode/packaging-mac-software-for-distribution
- Hardened Runtime: https://developer.apple.com/documentation/security/hardened-runtime
- Activation policies (Dock or not): https://developer.apple.com/documentation/appkit/nsapplication/activationpolicy-swift.enum
- Menu bar extras: https://developer.apple.com/documentation/swiftui/menubarextra and https://developer.apple.com/design/human-interface-guidelines/the-menu-bar
- Observation: https://developer.apple.com/documentation/observation
- Developer ID certificates: https://developer.apple.com/help/account/certificates/create-developer-id-certificates/
- App-specific passwords: https://support.apple.com/102654
