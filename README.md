# macOS Sparkle Updates Agent Skill

![macOS Sparkle Updates](assets/banner.jpg)

![Version 1.2.0](https://img.shields.io/badge/version-1.2.0-blue)
![Sparkle 2](https://img.shields.io/badge/Sparkle-2-orange)
![macOS 27+](https://img.shields.io/badge/macOS-27%2B-lightgrey)
![Xcode 27+](https://img.shields.io/badge/Xcode-27%2B-blue)
![Swift 6.4+](https://img.shields.io/badge/Swift-6.4%2B-orange)
![License: MIT](https://img.shields.io/badge/license-MIT-green)

Ship secure in-app updates for your Mac app with [Sparkle 2](https://sparkle-project.org/), using any AI coding tool that supports the [Agent Skills open format](https://agentskills.io/home).

The skill takes your agent from "add a Check for Updates button" to a release your users can trust: Sparkle integration, Developer ID signing, notarization, EdDSA-signed appcasts, publishing, and a real update test, without your passwords or private keys ever going through the chat.

## Who this is for

- Developers who distribute a Mac app outside the Mac App Store and want automatic updates.
- Teams adding Sparkle 2 for the first time, or auditing an existing Sparkle 2 setup.
- Anyone whose release process is a list of manual steps they always get slightly wrong: signing, notarizing, stapling, and building the appcast.

## My other skills

They work on their own or together, and each one covers a different part of the same app:

| | Skill | What it does |
|---|---|---|
| <img src="assets/skills/native-app-designer.png" width="44" alt=""> | **[Native App Designer](https://github.com/jorgemrht/native-app-designer)** | Designs the app: every screen and state, with native components, before any code |
| <img src="assets/skills/apple-development.png" width="44" alt=""> | **[Apple Development](https://github.com/jorgemrht/jorgemrht-skills)** | Builds it: SwiftUI, concurrency, testing, accessibility, performance, and App Store review |
| <img src="assets/skills/vapor-skills.png" width="44" alt=""> | **[Vapor Skills](https://github.com/jorgemrht/vapor-skills)** | Gives it a backend in Swift, with Vapor, PostgreSQL, and an API contract |
| <img src="assets/skills/xcode-localizer.png" width="44" alt=""> | **[Xcode Localizer](https://github.com/jorgemrht/xcode-localizer)** | Translates it: String Catalogs in every language, a typed Swift API, and a report of each change |

## How to Use This Skill

### Option A: Using skills.sh (recommended)

One command installs the skill for Claude Code, Codex, Grok Build, and Antigravity:

```bash
npx skills add jorgemrht/macos-sparkle-updates --skill macos-sparkle-updates -a claude-code codex grok antigravity
```

Leave out `-a` to choose other agents, and add `-g` to install it for your user instead of the current project.

Then use the skill in your agent, for example:

> Use the macOS Sparkle Updates skill to add update checks to this app

### Option B: Claude Code Plugin

#### Personal Usage

1. Add the marketplace:

   ```bash
   /plugin marketplace add jorgemrht/macos-sparkle-updates
   ```

2. Install the skill:

   ```bash
   /plugin install macos-sparkle-updates@macos-sparkle-updates
   ```

Then invoke it with `/macos-sparkle-updates:macos-sparkle-updates`, or just describe what you need.

#### Project Configuration

To offer the skill to everyone working in a repository, add this to the repository's `.claude/settings.json`:

```json
{
  "enabledPlugins": {
    "macos-sparkle-updates@macos-sparkle-updates": true
  },
  "extraKnownMarketplaces": {
    "macos-sparkle-updates": {
      "source": {
        "source": "github",
        "repo": "jorgemrht/macos-sparkle-updates"
      }
    }
  }
}
```

When team members open the project, Claude Code prompts them to install it.

### Option C: Antigravity Plugin

```bash
agy plugin install https://github.com/jorgemrht/macos-sparkle-updates
```

The plugin manifest is in `.antigravity-plugin/plugin.json`.

### Option D: Grok Build Plugin

In the terminal:

```bash
grok plugin install jorgemrht/macos-sparkle-updates --trust
```

Without `--trust`, Grok shows what it would install and stops.

In the Grok Build app (formerly Cursor), clone this repository into the app's local plugins folder, which keeps its old name, then run **Developer: Reload Window**:

```bash
git clone https://github.com/jorgemrht/macos-sparkle-updates.git ~/.cursor/plugins/local/macos-sparkle-updates
```

The plugin manifest is `plugin.json`, in the [Agent Plugins](https://agent-plugins.org) open format.

### Option E: ChatGPT & Codex

Install for Codex with the skills CLI:

```bash
npx skills add jorgemrht/macos-sparkle-updates --skill macos-sparkle-updates -a codex -g
```

Then, in the Codex CLI or IDE extension, type `$macos-sparkle-updates` followed by your request, or pick it from `/skills`:

> `$macos-sparkle-updates Prepare and validate a signed, notarized release and its appcast`

You can also add this repository as a Codex plugin marketplace and install the plugin from it:

```bash
codex plugin marketplace add jorgemrht/macos-sparkle-updates
```

The plugin manifest is in `.codex-plugin/plugin.json`.

**How to verify:** ask your agent to audit your app's update setup. It should start by inspecting the project and showing a preflight table of what it found and what is missing, before changing anything.

## What This Skill Offers

### Add Sparkle the right way
- Works with SwiftUI, AppKit, menu bar, sandboxed, and Mac Catalyst apps, and apps that hide their Dock icon while running. A waiting update that Sparkle does not show itself appears in the app's own status menu and window toolbar, and, when the app has no Dock icon at that moment, in one notification per version, only if you say yes: through your app's existing notifications, or with a new permission prompt for your users if it has none.
- One long-lived updater, a "Check for Updates…" command, and the settings you choose (two toggles or one "Update automatically" switch, and "Check Now"), which Sparkle persists for you.
- Asks you how updates should behave, with Sparkle's options: whether Sparkle asks your users before checking, and whether updates install only with their yes or download on their own and install on quit, with a "Restart to Update" menu item if you want one. Then sets only the `Info.plist` policy keys that differ from Sparkle's defaults, and signed feeds.
- Extra setup for sandboxed apps only when your app actually uses App Sandbox.
- Adds the package from the command line too, including Xcode 27's JSON project format, and ships Sparkle's licence with your app.

### Sign and notarize every release
- Developer ID export and verification: Hardened Runtime, secure timestamp, no debug entitlements.
- Notarization with `notarytool`, reading the notary log, and stapling ZIP and DMG updates correctly.

### Publish a trustworthy appcast
- EdDSA keys with `generate_keys`, and `generate_appcast` with release notes, deltas, beta channels, critical updates, and phased rollouts.
- Hosting on your own server or on GitHub Releases, without breaking the addresses of older versions.
- A script that checks a release as an installed app would, with the public key only: versions, sizes, signatures, addresses, notarization, and Gatekeeper, before uploading and again on the public address.

### Test the update for real
- A script for the local test before publishing: it updates your app from one build to the next on your Mac with a throwaway key, and checks that tampered archives and feeds are refused.
- Updating from an older signed and notarized build, the "no update available" case, and your automatic-update policy.

### Keep your secrets yours
- It never asks for a password, token, or private key in chat. Credentials stay in your Keychain, and you run the credential commands yourself.
- It stops and tells you what is missing instead of guessing, and asks before signing, notarizing, or uploading anything.

### What you need

A Mac on macOS 27 or later with Xcode 27.0 or later and Swift 6.4 or later, and an app built with Xcode with a macOS 27.0 or later deployment target, in the Swift 6 language mode with main-actor default isolation and Approachable Concurrency. The skill checks these first and stops if any is older; it uses the newest macOS 27 and Swift 6.4 APIs and has no fallbacks for older versions. Also an Apple Developer Program membership with a `Developer ID Application` certificate, notarization credentials (an app-specific password or an App Store Connect API key), and HTTPS hosting for your updates. The skill checks all of this first and tells you exactly what is missing.

## Skill Structure

```
skills/macos-sparkle-updates/
├── SKILL.md                     # Workflow, checklist, and safety rules
├── agents/
│   └── openai.yaml              # Display metadata for Codex
├── assets/
│   ├── icon.png                 # Icon for Codex and the plugin listings
│   └── icon-small.png           # Small icon for Codex
├── evals/                       # Test cases for claude plugin eval, with small sample projects
├── references/
│   ├── sparkle-integration.md   # Package, Sparkle's licence, Info.plist keys, updater code, settings, sandboxing, existing setups
│   ├── waiting-updates.md       # Reminders in menus and windows, the update notification, "Restart to Update"
│   ├── credentials.md           # notarytool Keychain profiles
│   ├── keys-and-security.md     # EdDSA key backup and rotation, CI signing, signed feeds
│   ├── release.md               # Archive, check, DMG or ZIP, notarize, staple, generate_appcast, publish
│   ├── github-releases.md       # Hosting the archives and the appcast on GitHub Releases
│   ├── appcast.md               # Critical, major, beta, and phased releases, release notes, deltas, .pkg updates
│   └── testing.md               # Local test, release test, resetting state, troubleshooting
└── scripts/
    ├── local-test.sh            # Updates build N to N+1 on this Mac, and refuses tampered updates
    └── verify-release.swift     # Checks a release with the public key only, before and after publishing
```

The plugin manifests are in `.claude-plugin/` for Claude Code, `.antigravity-plugin/` for Antigravity, `plugin.json` for Grok Build, and `.codex-plugin/` for Codex, with its marketplace in `.agents/plugins/marketplace.json`.

## Contributing

Contributions are welcome. Please read [CONTRIBUTING.md](CONTRIBUTING.md) first. In short:

- Keep Markdown concise. Every line of `SKILL.md` costs tokens each time the skill loads.
- Do not repeat what models already know.
- All work is licensed under the MIT License.
- Follow the [Code of Conduct](CODE_OF_CONDUCT.md).

Changes between versions are listed in [CHANGELOG.md](CHANGELOG.md).

## About the Author

Created by [Jorgemrht](https://github.com/jorgemrht).

## License

This skill is open source and available under the MIT License. See [LICENSE](LICENSE) for details.
