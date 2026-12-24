# Release: Xcode archive, notarize, staple, appcast

## Contents

- Xcode archive and export
- Verify the exported app
- Package
- Notarize
- Staple and build the final update archive
- Generate the appcast
- Publish

## Xcode archive and export

Use Xcode's Developer ID workflow so nested code (including Sparkle's helpers and XPC services) is signed inside-out with Hardened Runtime and a secure timestamp, and `get-task-allow` is stripped:

- Xcode: Product > Archive > Distribute App > Direct Distribution. Xcode can also upload to the notary service and staple the app for you; if it did, skip to "Package".
- Scripted:

  ```sh
  xcodebuild archive -scheme SCHEME -archivePath build/App.xcarchive
  xcodebuild -exportArchive -archivePath build/App.xcarchive \
    -exportOptionsPlist ExportOptions.plist -exportPath build/export
  ```

  `ExportOptions.plist` uses `method` for Developer ID (run `xcodebuild -help` for the current keys; the easiest source is one manual export from Xcode).

Never pass `--deep` when signing. If the Xcode archive is a "Generic Xcode Archive", set Skip Install (`SKIP_INSTALL = YES`) on embedded targets.

## Verify the exported app

```sh
codesign --verify --deep --strict --verbose=2 /path/to/App.app
codesign -dvv /path/to/App.app
codesign -d --entitlements - --xml /path/to/App.app | plutil -convert xml1 -o - -
spctl --assess --type exec -vvv /path/to/App.app
plutil -extract SUPublicEDKey raw /path/to/App.app/Contents/Info.plist   # the same key as generate_keys -p
```

Require: `Authority=Developer ID Application: …` with the intended Team ID, `flags=…(runtime)`, a `Timestamp=` line (a `Signed Time=` line means no secure timestamp), and no `com.apple.security.get-task-allow`. Stop if `SUPublicEDKey` is missing, empty, or another key. `--deep` is fine for verifying, never for signing.

## Package

Sparkle update archive formats: ZIP, DMG, `.tar.*`, `.aar`, and installer packages. The same file can serve website downloads and Sparkle updates. Name the app inside exactly like the app it replaces. For `.pkg`, see [appcast.md](appcast.md#installer-package-pkg-updates).

Choosing between ZIP and DMG:

- **DMG** (Sparkle's recommendation for website downloads): signed with Developer ID, stapled directly, and the only format that allows changing EdDSA keys later when `SUVerifyUpdateBeforeExtraction` is on.
- **ZIP**: smaller workflow, but cannot be stapled itself (see below). Put only the app inside to reduce app translocation issues.

Commands:

- ZIP (preserves symlinks and metadata):

  ```sh
  ditto -c -k --sequesterRsrc --keepParent App.app App.zip
  ```

- DMG: put only the app and an `/Applications` symlink in a folder (copy with `ditto`, not `cp`), create a read-only zlib-compressed UDIF image (`UDZO`), check it, and sign it with the Developer ID Application identity:

  ```sh
  mkdir dmg-root && ditto App.app dmg-root/App.app && ln -s /Applications dmg-root/Applications
  hdiutil create -srcfolder dmg-root -volname "App" -fs APFS -format UDZO -o App.dmg
  hdiutil verify App.dmg
  codesign -s "Developer ID Application: NAME (TEAM_ID)" --timestamp -i BUNDLE_ID.dmg App.dmg
  ```

  Why `UDZO`: Apple's "Packaging Mac software for distribution" requires a distribution DMG to be "a UDIF-format read-only zip-compressed disk image (type `UDZO`)", and its notarization guide asks to avoid heavily compressed images. Sparkle opens any DMG and only suggests APFS with lzfse (`ULFO`) for faster decompression, so `-fs APFS` meets Sparkle's suggestion while `UDZO` meets Apple's requirement. Use `ULFO` only if the user chooses it knowingly. Check the format with `diskutil image info App.dmg` (`hdiutil imageinfo` is deprecated). A DMG window layout (background, icon positions) does not change the format: convert the final image to `UDZO` before signing.

## Notarize

```sh
xcrun notarytool submit App.zip --keychain-profile "PROFILE_NAME" --wait
xcrun notarytool log SUBMISSION_ID --keychain-profile "PROFILE_NAME" notary-log.json
```

Require `status: Accepted`. Read the log every time; it can contain warnings even when accepted. Common rejection messages and fixes are in Apple's "Resolving common notarization issues". Apple asks to stay under 75 notarizations per day.

## Staple and build the final update archive

- ZIP: a ZIP cannot be stapled. Staple the app, verify, then create a new ZIP from the stapled app. That new ZIP is the update archive.

  ```sh
  xcrun stapler staple App.app
  xcrun stapler validate App.app
  ditto -c -k --sequesterRsrc --keepParent App.app App.zip
  ```

- DMG: staple the DMG itself.

  ```sh
  xcrun stapler staple App.dmg
  xcrun stapler validate App.dmg
  codesign --verify --strict --verbose=2 App.dmg
  codesign -dvv App.dmg
  ```

  The DMG must show `Authority=Developer ID Application: …` and a `Timestamp=` line. Then mount it read-only at a new mount point and run the app checks from "Verify the exported app" (`spctl --assess --type exec` included) on the app inside it; detach it afterwards.

After this point the update archive is immutable. Any change means re-signing, re-notarizing, and regenerating the appcast.

## Generate the appcast

```sh
/path/to/Sparkle/bin/generate_appcast /path/to/updates-folder
```

- The folder holds the archives (keep previous ones for deltas), optional release notes named like the archive (`App 1.1.zip` + `App 1.1.md` or `.html`), and the existing appcast, which is updated in place.
- The appcast file name comes from `SUFeedURL` unless `-o` is used.
- Useful options: `--account NAME` (Keychain account of the EdDSA key, default `ed25519`), `--download-url-prefix URL`, `--release-notes-url-prefix URL`, `--channel NAME`, `--maximum-deltas N`, `--phased-rollout-interval SECONDS`, `--critical-update-version VERSION`. Run `generate_appcast -h` for the installed version's full list.
- The tool infers the minimum macOS and hardware requirements from the app bundle.
- Older archives may be moved to `old_updates/`; exclude that folder from upload if the user does not want it public.
- With `SURequireSignedFeed`, the appcast and release notes are signed, and the 2.11 or later tool adds the app's `sparkle:bundleIdentifier` to the channel, also in an existing feed that lacks it. Do not edit them afterwards; re-run the tool.
- `sign_update FILE` prints `sparkle:edSignature` and `length` for one file if the appcast is maintained by hand.
- Critical, major, informational, phased, and channel releases: see [appcast.md](appcast.md).

## Publish

Ask before uploading. Upload the archive, `.delta` files, and release notes first, then the appcast. Fetch each public URL and confirm the bytes match (for example compare `shasum -a 256` of the download with the local file).

Keep every shipped archive (deltas and tests need them) and the app and Sparkle `.dSYM` files for crash symbolication.

Then run the checks in [testing.md](testing.md).

Sources:
- https://developer.apple.com/documentation/xcode/creating-distribution-signed-code-for-the-mac
- https://developer.apple.com/documentation/xcode/packaging-mac-software-for-distribution
- https://developer.apple.com/documentation/security/customizing-the-notarization-workflow
- https://developer.apple.com/documentation/security/resolving-common-notarization-issues
- https://sparkle-project.org/documentation/publishing/
- `man hdiutil`, `man diskutil`
- https://sparkle-project.org/documentation/#4-distributing-your-app
- `generate_appcast -h`, `generate_keys -h` (Sparkle 2.11.1)
