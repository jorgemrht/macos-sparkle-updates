# Changelog

## 1.2.0

Checked on 31 December 2026 against Sparkle 2.11.2 (source, headers, tools, documentation, and security advisories), GitHub's documentation, and Xcode 27.3 with Swift 6.4.4.

### Changed
- Sparkle 2.11.2 or later is now the minimum. It fixes a local privilege escalation to root in the installer of apps whose Sparkle helpers have no Team ID (GHSA-x8vx-9cjg-vr2f). It changes no key or API.
- `SKILL.md` is 30% shorter. Reminders, the update notification, and "Restart to Update" have their own reference, read only by the apps that need them.
- The local test is now a script instead of a list of manual steps.
- Disk images are made with `diskutil image create`: macOS 27 marks `hdiutil create` as deprecated.
- New icon and banner, in the same style as the author's other skills, which the README now links.

### Added
- `scripts/verify-release.swift` checks a release as an installed app would, with the public key only: size and EdDSA signature of the archive, deltas, and feed, versions, Apple signature, Team ID, notarization ticket, Gatekeeper, and that the older releases in the feed are still served. It runs on the files before uploading and on the public address afterwards.
- `scripts/local-test.sh` updates build N to N+1 on this Mac with a throwaway key and a feed on `localhost`, checks that a tampered archive and feed are refused, and puts the app's settings back. It refuses builds signed with Developer ID.
- Hosting on GitHub Releases: the addresses to use, publishing from a draft, and the traps (older versions whose address changes, beta channels, file names with spaces, immutable releases).
- An example for apps that already use notifications: the app keeps its own delegate, which passes on the response to the update notification.
- Sparkle's keys set as `INFOPLIST_KEY_…` build settings never reach the app, and Xcode gives no warning: they need a property list.
- `syspolicy_check` before submitting to Apple and after stapling.
- An eval for a release published on GitHub.
- Plugins for Antigravity (`.antigravity-plugin/plugin.json`) and Grok Build (`plugin.json`, in the Agent Plugins open format).

### Fixed
- `generate_appcast` options such as `--channel` and `--critical-update-version` apply only to items it creates. The skill now says that they do nothing to a version already in the appcast, and how to change one.
- Gatekeeper is checked after notarizing and stapling. Before that, it rejects every Developer ID app.
- In an app that runs from a read-only or translocated path, only scheduled checks stay silent: "Check for Updates…" does tell the person.
- When Sparkle's releases page cannot be reached, the steps given to the user name 2.11.2 instead of leaving a placeholder.

### Removed
- The Cursor plugin manifest (`.cursor-plugin/plugin.json`). Cursor is now the Grok Build app, which reads `plugin.json`.

## 1.1.0

Checked on 24 December 2026 against Sparkle 2.11.1 (source, headers, tools, documentation, and security advisories) and Xcode 27.3 with Swift 6.4.4.

### Changed
- Sparkle 2.11.1 or later is now the minimum. 2.11 fixes a sandbox escape in sandboxed apps (GHSA-rw5q-p75w-q253) and 2.11.1 memory-safety errors when applying delta updates (GHSA-gp69-q8j4-86h7).
- An app already pinned to an older Sparkle 2 no longer looks like a reason to stop: the skill says which security fixes it lacks and asks whether to raise the pin.
- Signed feeds now come with `SURequireFeedBundleIdentifier`, as Sparkle recommends since 2.11, and the checks on the generated appcast include its `sparkle:bundleIdentifier`.
- Changing EdDSA keys with `SUVerifyUpdateBeforeExtraction` on needs a DMG that is notarized and stapled, not only signed with Developer ID, as Sparkle's documentation now says.
- `sparkle:minimumSystemVersion` no longer has to be a three-part version.
- Security fixes are looked up in Sparkle's release notes and GitHub security advisories: its "Security and Reliability" page does not list every release.
- The local test signs with a throwaway EdDSA key in a file (`--ed-key-file`), never with the real one.
- The graders of the five long evals read the file or the reply they judge. Before, they read the whole session, of which the judge only gets the first and last messages, so it often never saw the code.

### Added
- The security keys new in Sparkle 2.11: `SURequireFeedBundleIdentifier`, `SUAllowsKeyRotationBeforeExtraction`, and `SUAllowsPackageUpdates`, with what each requires. The 1.0.0 entry below lists notes on the last two, but that version did not include them.
- For updates that download on their own, a table of what returning `true` or `false` from `updater(_:willInstallUpdateOnQuit:immediateInstallationBlock:)` does, and that "Check Now" is disabled while "Restart to Update" is offered.
- Local tests with automatic downloads on: quitting cancelled, and a tampered archive.
- Sandboxed apps can only update the bundle that contains their copy of Sparkle (2.11).
- `evals/check-projects.sh`, which builds and checks on your Mac the projects the evals leave behind: eval runs have no network and cannot build.
- What to do when `xcodebuild` waits for a Keychain dialog while it downloads the Sparkle package.
- Troubleshooting for an updater that does not start, a feed refused for its bundle identifier, a "Restart to Update" that does nothing, and a switch that stays on with downloads off.

### Fixed
- "Restart to Update" no longer hides critical updates: the delegate returns `false` for them, so they are offered at once, in Sparkle's alert or through the app's reminders.
- The downloaded update and its installation block are forgotten when the update cycle ends, so the menu never offers one that can no longer be installed.
- The single "Update automatically" switch now also turns downloads off: Sparkle ignores that change once checks are off, so downloads go off first.
- When the EdDSA key does not exist yet, `SUPublicEDKey` is added as an empty string, which keeps Sparkle from starting. With the key missing, a signed app with an HTTPS feed starts and accepts updates on Apple's code signature alone. The checks before a release now include the key.
- The update notification is withdrawn at launch once its version is installed, and opening an old one shows the app and does not check for updates.

## 1.0.0

Checked in December 2026 against:
- Sparkle 2.10.1: its headers, `generate_appcast -h`, and its documentation (including the gentle-reminders, customization, publishing, and App Transport Security pages);
- Apple's documentation, Human Interface Guidelines, and SwiftUI guidance;
- Xcode 27's `xcodeproj` and `xcprojformatter` tools.

### Added
- `macos-sparkle-updates` skill in the Agent Skills format, for Claude Code, Codex, Cursor, GitHub Copilot, Gemini CLI, OpenCode, and other compatible agents.
- Requirements, stated in the `compatibility` field and checked before anything else: macOS 27 or later, Xcode 27.0 or later, Swift 6.4 or later, and an app built with Xcode that has a macOS 27.0 or later deployment target, the Swift 6 language mode, main-actor default isolation, and Approachable Concurrency. The skill stops and names what is missing, with no workaround for older versions. Sparkle 2 only: Sparkle 1 or DSA keys stop the skill.
- An update policy asked in step 2, with Sparkle's options and no choice made for the user:
  - how automatic checks start: Sparkle asks the person (its default, which since 2.4 also offers automatic download), on from the first launch, or off;
  - how updates install: always with the person's yes, the person may turn on automatic install, or download on their own and install on quit;
  - which settings the app shows: two toggles, or one "Update automatically" switch, and "Check Now";
  - whether to add the update notification. Apple sets no update policy for Developer ID apps; the App Review Guidelines' update rule applies only to the Mac App Store.
- A workflow that:
  - inspects the project, including:
    - its project format (classic or Xcode 27's JSON `project.xcproj`);
    - its runpath search paths;
    - whether it shows a Dock icon always, never, or only some of the time;
    - whether it already uses notifications;
    - where it lists third-party licences;
  - resolves release inputs in a sanitized preflight table, and stops on anything missing.
- Sparkle 2 integration:
  - Setup with Swift Package Manager, Carthage, or by hand. The Swift package is added from the command line (`xcodeproj pkg add --exact`, `xcodeproj pkg link`, and `xcprojformatter --update` when the project uses it) or from Xcode's menu.
  - A check that the target's runpath search paths include `@executable_path/../Frameworks`, and a launch of the built app, so an app that builds but cannot load Sparkle is caught.
  - One `SPUStandardUpdaterController`, owned by an `@Observable` model that mirrors Sparkle's KVO properties and is held with `@State`, as SDK 27's `@State` macro expects. The settings toggles bind to it and stay in step with changes Sparkle makes.
  - The app keeps its own reference to each delegate, because Sparkle holds them weakly.
  - `Info.plist` policy and security keys, with notes on `SUAllowsKeyRotationBeforeExtraction` and `SUAllowsPackageUpdates` for Sparkle 2.11 and later.
  - Sparkle's licence, shipped with the app:
    - the pinned version's `LICENSE` is committed into the repository;
    - a Run Script phase that declares its input and output copies it into the app with `cp -f` (the package's copy is read-only);
    - it is shown where the app lists third-party licences, or wherever the user chooses.
  - Sandboxed apps, Mac Catalyst, plug-ins, and AppKit apps.
- Updates that download on their own: Sparkle installs them on quit, and with "Restart to Update" the app menu and the status item's menu offer "Restart to Update to APP VERSION…", which runs Sparkle's immediate installation block from `updater(_:willInstallUpdateOnQuit:immediateInstallationBlock:)`.
- Gentle reminders for a waiting scheduled update, as Sparkle's gentle-reminders page and Apple's Human Interface Guidelines describe:
  - The app shows its own reminder only when Sparkle does not show the update itself (`handleShowingUpdate` is `false`).
  - `UpdateReminders` is a delegate with a main-actor isolated conformance. It shows "Update Available: VERSION…" in the status item's menu and an "Update Available" toolbar item in the app's windows.
  - The update notification:
    - It is sent once per new version, only while the app has no Dock icon, read with `NSApp.activationPolicy()` when the update is found. An app that loses its Dock icon while an update waits calls `appDidBecomeDockless()`.
    - It is added only if the user says yes in step 2: through the app's existing notifications with no new permission, or otherwise with a permission prompt for the app's users.
    - The version is marked as notified only after the system accepts the notification, and the notification is withdrawn once the user attends to the update.
  - Update texts with a variable carry a comment for translators, as Apple's SwiftUI localization guidance asks.
  - Choosing any reminder opens Sparkle's window. The app never joins the Dock, badges the Dock icon, or marks the status item for an update.
  - A sample app with windows, a `MenuBarExtra`, and the app-menu command.
  - Notes that the system may hide menu bar extras and that notifications may be off.
- Release steps:
  - The skill stops to ask before signing, notarizing, and uploading, and rebuilds after fixing the cause when notarization is rejected.
  - Developer ID export and verification.
  - ZIP or read-only `UDZO` DMG packaging, as Apple's packaging guide requires, with `hdiutil verify`.
  - Notarization with `notarytool`, stapling, and DMG checks after stapling.
  - `generate_appcast` and publishing. Because `generate_appcast` re-signs hand edits, the skill restores the last published appcast before running it again.
- Appcast options: critical, major, informational, phased, and channel releases, release notes, signed feeds, delta updates, and `.pkg` updates.
- EdDSA key backup and rotation, and signing in CI.
- Testing:
  - A local test before publishing. It builds N and N+1, serves an appcast from `localhost`, and points the app's feed there through its user defaults. It then checks the update, "up to date", a tampered archive, a tampered signed appcast, and the gentle reminders, and cleans up after itself.
  - A release test that updates from a notarized older build.
  - A test plan and a troubleshooting table.
- A rule for differences: when a tool's `--help` or the installed Sparkle's headers disagree with the skill, the agent trusts them, tells the user, and names the source in the report; for anything the skill does not cover, it uses the official documentation and names the page.
- Development builds: `-SUEnableAutomaticChecks NO` as a launch argument in the scheme, as `SPUUpdater.h` says for testing, in place of compiling Sparkle out.
- Credential rules: the user creates notarization profiles in their own terminal, and no secret ever goes into chat, source, scripts, or logs.
- Evals in `skills/macos-sparkle-updates/evals/`, in the format `claude plugin eval` reads:
  - a menu bar app integration;
  - an app with a window and a menu bar item whose Dock icon comes and goes, which already uses notifications;
  - a request that says nothing about how updates behave, where the skill asks before editing;
  - updates that download on their own, with "Restart to Update" and one settings switch;
  - a project below the requirements;
  - an app-specific password pasted into chat.
- `agents/openai.yaml` metadata for Codex, with the skill's icons.
- An icon for the Claude Code and Cursor plugins, and the README banner.
- Plugins:
  - a Claude Code plugin marketplace (`.claude-plugin/`), installable with `/plugin install`;
  - a Codex plugin (`.codex-plugin/plugin.json`) with its marketplace (`.agents/plugins/marketplace.json`);
  - a Cursor plugin manifest (`.cursor-plugin/plugin.json`).
