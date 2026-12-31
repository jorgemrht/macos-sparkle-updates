# Release: Xcode archive, notarize, staple, appcast

## Contents

- Xcode archive and export
- Check the exported app
- Package
- Notarize
- Staple, then check with Gatekeeper
- Generate the appcast
- Publish and verify
- When a step fails

## Xcode archive and export

Use Xcode's Developer ID workflow, so nested code (Sparkle's helpers and XPC services included) is signed inside-out with Hardened Runtime and a secure timestamp, and `get-task-allow` is stripped:

- Xcode: Product > Archive > Distribute App > Direct Distribution. Xcode can also notarize and staple the app for you; if it did, go on to "Package".
- Scripted, with an `ExportOptions.plist` that has these two keys (`xcodebuild -help` lists the rest):

  ```sh
  xcodebuild archive -scheme SCHEME -archivePath build/App.xcarchive
  plutil -create xml1 ExportOptions.plist
  plutil -insert method -string developer-id ExportOptions.plist
  plutil -insert teamID -string TEAM_ID ExportOptions.plist
  xcodebuild -exportArchive -archivePath build/App.xcarchive \
    -exportOptionsPlist ExportOptions.plist -exportPath build/export
  ```

Never pass `--deep` when signing. If the Xcode archive is a "Generic Xcode Archive", set Skip Install (`SKIP_INSTALL = YES`) on embedded targets.

## Check the exported app

```sh
codesign --verify --deep --strict --verbose=2 App.app
codesign -dvv App.app
codesign -d --entitlements - --xml App.app | plutil -convert xml1 -o - -
syspolicy_check notary-submission App.app                 # the notary service's own checks, on this Mac
plutil -extract SUPublicEDKey raw App.app/Contents/Info.plist   # the same key as generate_keys -p
```

Require `Authority=Developer ID Application: …` with the intended Team ID, `flags=…(runtime)`, a `Timestamp=` line (`Signed Time=` means no secure timestamp), and no `com.apple.security.get-task-allow`. Stop if `SUPublicEDKey` is missing, empty, or another key. `--deep` is fine for verifying, never for signing.

Do not ask Gatekeeper yet: `spctl` rejects a Developer ID app that is not notarized ("Unnotarized Developer ID"), so it says nothing useful until the ticket is stapled.

## Package

Sparkle takes ZIP, DMG, `.tar.*`, `.aar`, and installer packages (for `.pkg`, see [appcast.md](appcast.md#installer-package-pkg-updates)). The same file can serve website downloads and updates. Name the app inside exactly like the app it replaces, and the archive without spaces.

- **DMG** (Sparkle's recommendation for website downloads): signed with Developer ID, stapled directly, and the only format that allows changing EdDSA keys later when `SUVerifyUpdateBeforeExtraction` is on.
- **ZIP**: smaller workflow, but it cannot be stapled itself. Put only the app inside.

ZIP (keeps symlinks and metadata):

```sh
ditto -c -k --sequesterRsrc --keepParent App.app App-1.5.zip
```

DMG, with only the app and an `/Applications` symlink (copy with `ditto`, not `cp`):

```sh
mkdir dmg-root && ditto App.app dmg-root/App.app && ln -s /Applications dmg-root/Applications
diskutil image create from --format UDZO --volumeName "App" dmg-root App-1.5.dmg   # hdiutil create is deprecated
hdiutil verify App-1.5.dmg
codesign -s "Developer ID Application: NAME (TEAM_ID)" --timestamp -i BUNDLE_ID.dmg App-1.5.dmg
```

Apple's packaging guide requires `UDZO` for distribution; Sparkle suggests `ULFO` only for speed, so use that one only if the user chooses it. A window layout does not change the format: convert the final image to `UDZO` before signing, and check it with `diskutil image info`.

## Notarize

```sh
xcrun notarytool submit App-1.5.zip --keychain-profile "PROFILE_NAME" --wait
xcrun notarytool log SUBMISSION_ID --keychain-profile "PROFILE_NAME" notary-log.json
```

Require `status: Accepted`, and read the log even then: it can hold warnings.

## Staple, then check with Gatekeeper

- **ZIP**: staple the app, then make a new ZIP from it. That new ZIP is the update archive.

  ```sh
  xcrun stapler staple App.app && xcrun stapler validate App.app
  syspolicy_check distribution App.app
  spctl --assess --type exec -vv App.app        # accepted, source=Notarized Developer ID
  ditto -c -k --sequesterRsrc --keepParent App.app App-1.5.zip
  ```

- **DMG**: staple the DMG itself. It must show `Authority=Developer ID Application: …` and a `Timestamp=` line. Then mount it read-only at a new mount point, run `spctl` on the app inside, and detach it.

  ```sh
  xcrun stapler staple App-1.5.dmg && xcrun stapler validate App-1.5.dmg
  codesign --verify --strict --verbose=2 App-1.5.dmg && codesign -dvv App-1.5.dmg
  ```

From here on the update archive is immutable: any change means signing, notarizing, and generating the appcast again.

## Generate the appcast

```sh
SPARKLE_BIN/generate_appcast --download-url-prefix https://example.com/downloads/ UPDATES_FOLDER
```

- The folder holds the archives (keep previous ones for deltas), optional release notes named like the archive (`App-1.5.md` or `.html`), and the existing appcast, which is updated in place. Its name comes from `SUFeedURL` unless `-o` is used.
- `--download-url-prefix` must end in `/` (without it the last part of the path is dropped), and it is applied to every archive in the folder, older versions included. Without it, archives are expected next to the appcast. On GitHub Releases each version has its own address: see [github-releases.md](github-releases.md).
- **Release notes do not follow that prefix**: they are expected next to the address in `SUFeedURL`. If they are hosted elsewhere, pass `--release-notes-url-prefix` too (also ending in `/`), or `--embed-release-notes`.
- **Read its output.** With another key than the app's `SUPublicEDKey` it only prints a warning, exits with 0, and writes the item with no signature: no installed copy would accept it. Pass `--account NAME` if the key is not under the default account.
- **Release options apply only to items it creates.** `--channel`, `--critical-update-version`, `--phased-rollout-interval`, `--major-version`, and the like do nothing to a version already in the appcast. A beta published without `--channel` is offered to everyone, and running the tool again with it does not hide it: put back the appcast from before that version, then generate it again with the option.
- With `SURequireSignedFeed`, the appcast and release notes are signed and the app's `sparkle:bundleIdentifier` is added. Do not edit them afterwards.
- It keeps three versions per branch (`--maximum-versions`) and moves the files that neither the appcast nor a delta needs to `old_updates/`: leave that folder out of the upload if the user does not want it public.
- Release types and hand-written items: [appcast.md](appcast.md). The installed tool's options: `generate_appcast -h`.

## Publish and verify

`scripts/verify-release.swift`, in this skill's folder, checks a release as an installed app would, with the public key only: size and EdDSA signature of the archive, deltas, and feed; versions; Apple signature and Team ID; ticket and Gatekeeper; and that every older release in the feed is still served. It changes nothing.

1. Before uploading, on the generated files. `--app` is a build the users already have:

   ```sh
   xcrun swift SKILL_FOLDER/scripts/verify-release.swift UPDATES_FOLDER/appcast.xml --app OLDER/App.app --files UPDATES_FOLDER
   ```

2. Ask before uploading. Upload the archive, `.delta` files, and release notes first, and the appcast last.
3. After uploading, on the public address, with nothing but what users get:

   ```sh
   xcrun swift SKILL_FOLDER/scripts/verify-release.swift https://example.com/appcast.xml --app OLDER/App.app
   ```

A `FAIL` means the release is not ready: say which one. A release script that lives in the project needs its own copy of the file in the repository: this skill's folder is only on this Mac. For a first release there is no older build: pass `--public-key KEY`. For a release that changes the EdDSA key, pass `--app OLDER/App.app --public-key NEW_KEY`.

Keep every shipped archive (deltas and tests need them) and the app's and Sparkle's `.dSYM` files. Then run the checks in [testing.md](testing.md).

## When a step fails

- **Notarization `Invalid`**: read the log, fix the cause (Apple's "Resolving common notarization issues"), and start again from the archive with a new build number. Never submit the same file again.
- **`notarytool` interrupted or the connection lost**: the submission goes on. Find it with `xcrun notarytool history`, and wait for it with `xcrun notarytool wait SUBMISSION_ID`, both with the profile. Do not submit it again.
- **`stapler` finds no ticket**: check that the submission was `Accepted` and that this is the file that was submitted, not one signed or built again afterwards. Right after acceptance, wait a minute and repeat.

Sources:
- https://developer.apple.com/documentation/xcode/creating-distribution-signed-code-for-the-mac
- https://developer.apple.com/documentation/xcode/packaging-mac-software-for-distribution
- https://developer.apple.com/documentation/security/customizing-the-notarization-workflow
- https://developer.apple.com/documentation/security/resolving-common-notarization-issues
- https://developer.apple.com/forums/thread/706442 (Apple DTS, Gatekeeper and `syspolicy_check`), `man syspolicy_check`
- https://sparkle-project.org/documentation/publishing/
- `generate_appcast -h` and `generate_appcast/FeedXML.swift` (Sparkle 2.11.2)
