# Hosting updates on GitHub Releases

Read this when the update archives, or the appcast too, live on GitHub Releases. Only a public repository works: Sparkle downloads without signing in.

## Addresses

| File | Address |
|---|---|
| Update archive and deltas | `https://github.com/OWNER/REPO/releases/download/TAG/FILE` |
| Appcast, attached to each release | `https://github.com/OWNER/REPO/releases/latest/download/appcast.xml` |

`SUFeedURL` stays in every copy already installed, so choose it with the user before the first release:

- **The appcast on a domain the user owns** (or GitHub Pages with a custom domain), archives on GitHub: the repository can move or be renamed later. Recommend this one if they have a domain.
- **The appcast on GitHub too**: nothing else to host. `latest` is the release marked Latest, never a draft or a pre-release. Every release marked so must carry the appcast: one without it breaks update checks for everyone until it is added. A fix for an older version must not be marked Latest (`--latest=false`).

## Traps

- **Older items change address.** `--download-url-prefix` is applied to every archive in the folder, so version 1.4's item would point to `…/download/v1.5/App-1.4.zip`, which does not exist. Use `--maximum-versions 1`: archives stay in the folder and deltas from them are still made, but the appcast keeps only the newest item of each branch (channel, major version, minimum macOS). If that still leaves an older item, upload its archive, deltas, and notes to the new release as well.
- **Both prefixes end in `/`**, or the tag is dropped from the address. Without `--release-notes-url-prefix`, linked release notes are expected next to the appcast, not next to the archive.
- **No spaces or special characters in file names.** GitHub renames those files on upload, and the appcast's address then gives 404. Deltas are named after the app, so an app with a space in its name needs its deltas turned off (`--maximum-deltas 0`).
- **Beta channel.** A pre-release is never `latest`, so an appcast attached to it is never read: see "A beta" below.
- **Immutable releases** (a repository setting): nothing can be added or replaced once published. A beta then needs the appcast hosted elsewhere.
- Each file must be under 2 GiB.

## A stable release

Use a draft, so that nobody gets a release that is half uploaded:

```sh
TAG=v1.5
SPARKLE_BIN/generate_appcast --maximum-versions 1 \
  --download-url-prefix "https://github.com/OWNER/REPO/releases/download/$TAG/" \
  --release-notes-url-prefix "https://github.com/OWNER/REPO/releases/download/$TAG/" UPDATES_FOLDER
xcrun swift SKILL_FOLDER/scripts/verify-release.swift UPDATES_FOLDER/appcast.xml --app OLDER/App.app --files UPDATES_FOLDER
```

1. Ask, then push the tag and create the draft with the archive, the new `.delta` files, linked release notes if there are any, and the appcast: `gh release create "$TAG" --verify-tag --draft --title "App 1.5" --notes-file NOTES.md FILES…`
2. Check what GitHub stored, renamed files included: `gh release download "$TAG" --dir check`, then the same `verify-release.swift` on `check/appcast.xml` with `--files check`.
3. Ask before publishing: `gh release edit "$TAG" --draft=false --latest`
4. Check the public address: `verify-release.swift https://github.com/OWNER/REPO/releases/latest/download/appcast.xml --app OLDER/App.app`

If the appcast is hosted elsewhere, publish the GitHub release first and upload the appcast last.

## A beta

1. Generate it in a folder of its own that holds only the published appcast and the beta's archive, with `--channel beta`, `--maximum-versions 1`, and both prefixes with the beta's tag. The stable item then keeps its address. In the folder with the stable archives, that item would move to the beta's tag, and updates would fail for everyone. The beta has no deltas.
2. Run `verify-release.swift` on it, then create the release as above with `--prerelease`, and publish it with `--draft=false` only, never `--latest`.
3. Ask, then replace the appcast of the release marked Latest: `gh release upload STABLE_TAG appcast.xml --clobber`. It deletes the old file first, so checks fail for a moment; if the upload fails, repeat it at once.
4. Check the public address, for the beta and for the stable version (`--version BUILD`). Copy the new appcast back to the main updates folder: the next stable release starts from it.

`gh` uses the user's own login: never ask for a token.

Sources:
- https://docs.github.com/en/repositories/releasing-projects-on-github/linking-to-releases
- https://docs.github.com/en/repositories/releasing-projects-on-github/about-releases
- https://docs.github.com/en/rest/releases/assets, https://docs.github.com/en/rest/releases/releases
- https://docs.github.com/en/code-security/concepts/supply-chain-security/immutable-releases
- `gh release create --help`, `gh release upload --help`
- `generate_appcast` 2.11.2, run with several versions and prefixes
