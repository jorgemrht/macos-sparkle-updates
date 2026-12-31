# Appcast: release options and manual items

`generate_appcast` writes most of this for you (see [release.md](release.md#generate-the-appcast)). Use this file when a release needs more than a plain update, or when the appcast is maintained by hand.

## Contents

- Item template
- Versions and requirements
- Release types (critical, major, informational, phased, channels)
- Release notes
- Signed feeds by hand
- Delta updates
- Installer package (`.pkg`) updates

## Item template

```xml
<?xml version="1.0" encoding="utf-8"?>
<rss version="2.0" xmlns:sparkle="http://www.andymatuschak.org/xml-namespaces/sparkle">
  <channel>
    <title>MyApp</title>
    <item>
      <title>Version 1.5.1</title>
      <link>https://example.com/myapp</link>
      <sparkle:version>1248</sparkle:version>
      <sparkle:shortVersionString>1.5.1</sparkle:shortVersionString>
      <sparkle:minimumSystemVersion>27.0.0</sparkle:minimumSystemVersion>
      <sparkle:releaseNotesLink>https://example.com/myapp/1.5.1.html</sparkle:releaseNotesLink>
      <pubDate>Mon, 05 Oct 2026 19:20:11 +0000</pubDate>
      <enclosure url="https://example.com/downloads/MyApp-1.5.1.zip"
                 sparkle:edSignature="SIGNATURE_FROM_sign_update"
                 length="LENGTH_FROM_sign_update"
                 type="application/octet-stream" />
    </item>
  </channel>
</rss>
```

- Put `sparkle:version` and `sparkle:shortVersionString` as item elements, not on the enclosure.
- Get `sparkle:edSignature` and `length` from `sign_update FILE`; never type them by hand.
- URL-encode non-ASCII characters and spaces in URLs.
- `<link>` is where users go when they cannot update in place (for example an incompatible macOS).

## Versions and requirements

| Element | Use |
|---|---|
| `sparkle:version` | Must equal the new build's `CFBundleVersion`. |
| `sparkle:minimumSystemVersion` / `sparkle:maximumSystemVersion` | `generate_appcast` infers the minimum from `LSMinimumSystemVersion`; a hand-written item for this skill's apps states `27.0.0` (or the app's higher minimum). |
| `sparkle:hardwareRequirements` | `arm64` to require Apple silicon. |
| `sparkle:minimumUpdateVersion` | Lowest installed version allowed to see this update. |

## Release types

The `generate_appcast` options below apply only to an item it creates in that run. To change a version that is already in the appcast, put back the appcast from before that version and generate it again with the option.

- **Critical**: `<sparkle:criticalUpdate></sparkle:criticalUpdate>` (shown promptly, cannot be skipped). `<sparkle:criticalUpdate sparkle:version="1.2.4">` makes it critical only for versions below 1.2.4. `generate_appcast --critical-update-version`.
- **Major or paid upgrade**: `<sparkle:minimumAutoupdateVersion>2.0</sparkle:minimumAutoupdateVersion>`: older versions always see the update alert instead of installing silently, and users may skip the major version. Add `sparkle:ignoreSkippedUpgradesBelowVersion` to re-offer a later release. `generate_appcast --major-version`.
- **Informational (download from website)**: `<sparkle:informationalUpdate/>` with an optional list of `<sparkle:version>` or `<sparkle:belowVersion>` children, plus `<link>`. Useful as a safety net when in-app updating is not possible for some versions. `generate_appcast --informational-update-versions … --link …`.
- **Phased rollout**: `<pubDate>` plus `<sparkle:phasedRolloutInterval>86400</sparkle:phasedRolloutInterval>` releases to 7 groups, one per interval. It does not apply to critical updates or manual checks. `generate_appcast --phased-rollout-interval`.
- **Channels** (beta, staging): `<sparkle:channel>beta</sparkle:channel>`. The app opts in with `allowedChannels(for:)`; every updater always sees the default channel. Channels are for builds that later reach the default channel, not for parallel products. `generate_appcast --channel beta`.

## Release notes

- Linked: `<sparkle:releaseNotesLink>`. With `generate_appcast`, an `.html` or `.md` file named like the archive is picked up automatically.
- Embedded: `<description><![CDATA[ … ]]></description>`, or `<description sparkle:format="markdown">` or `sparkle:format="plain-text"`. `generate_appcast --embed-release-notes`.
- Localized: one `sparkle:releaseNotesLink` per language with `xml:lang="de"`.
- Version history: `<sparkle:fullReleaseNotesLink>` is offered when no update is available.
- HTML notes can de-emphasize versions the user already has: elements with `data-sparkle-version="N"` matching the installed `CFBundleVersion` get the `sparkle-installed-version` class (not with the Downloader XPC service).

## Signed feeds by hand

Prefer `generate_appcast`, which signs the appcast and release notes when the app sets `SURequireSignedFeed`. By hand:

1. `sign_update release-notes.html` and add the printed `sparkle:edSignature` and `sparkle:length` to `sparkle:releaseNotesLink`.
2. With `SURequireFeedBundleIdentifier`, add `<sparkle:bundleIdentifier>BUNDLE_ID</sparkle:bundleIdentifier>` to the `<channel>`, before the items (one per app if several share the feed). `generate_appcast` 2.11 or later adds it to every signed feed.
3. Run `sign_update appcast.xml` last. Any later edit requires signing again.

## Delta updates

`generate_appcast` creates and signs `.delta` files from the previous archives in the updates folder and picks the right format. Upload them with the release. Deltas only apply when the installed app matches the original bytes, so test with genuine older builds. Keep changes small between versions (do not touch files that did not change, avoid renames) to keep deltas small. Manual creation uses `BinaryDelta create --version=N old.app new.app patch.delta`; see Sparkle's delta-updates page for the format table.

## Installer package (`.pkg`) updates

Only for apps whose installation truly needs a package; daemons and system extensions do not (use `SMAppService` and the system extension APIs instead). Drawbacks: every install asks for an administrator password, no silent installs, no deltas, no EdDSA key-rotation fallback, and `generate_appcast` cannot build the item.

- Serve the flat `.pkg` directly (bare package) and sign it with `Developer ID Installer`, then notarize and staple it.
- Write the item by hand with `sign_update MyApp.pkg` for the enclosure signature and length. Inside a ZIP instead, add `sparkle:installationType="package"` to the enclosure.
- Enable signed feeds and `SURequireFeedBundleIdentifier`: without them, whoever controls the feed can offer an older signed package, or another product's, as a new update. If other products share the same EdDSA key, sign their feeds too, or set `SUAllowsPackageUpdates = NO` in those that take no packages.
- Test from a notarized build or one installed by the package; development builds may fail.

Sources:
- https://sparkle-project.org/documentation/publishing/
- https://sparkle-project.org/documentation/delta-updates/
- https://sparkle-project.org/documentation/package-updates/
- https://sparkle-project.org/documentation/api-reference/Classes/SUAppcastItem.html
- `generate_appcast -h`
