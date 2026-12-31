# EdDSA keys and update security

## The signing key

- `generate_keys` creates the private key in the login Keychain and prints the public key for `SUPublicEDKey`. Running it again prints the same public key; `generate_keys -p` only looks it up. It never overwrites an existing key.
- One key can sign every app. Use `--account NAME` (default `ed25519`) to keep separate keys per organization, and pass the same `--account` to `generate_appcast` and `sign_update`.
- Erasing the Keychain or the Mac erases the key. Ask the user where the backup goes (outside the repository), unless they already said, and export it there with `generate_keys -x FILE` without opening it. Restore it on another Mac with `generate_keys -f FILE`. The exported file is the private key: never commit it, print it, or paste it.
- Keep the key off the web server that hosts the appcast and archives. A compromised server must not be able to sign updates.

## Rotating keys

Shipped apps only accept updates signed by the key they embed. Sparkle allows one change at a time, for regular app updates (not `.pkg`):

- Change either the Developer ID certificate or the EdDSA key in a release, never both.
- With `SUVerifyUpdateBeforeExtraction` on, an EdDSA key change is only accepted from a Developer ID signed, notarized, and stapled DMG.
- Since 2.11, `SUAllowsKeyRotationBeforeExtraction = NO`, or signed feeds with `SUSignedFeedFailureExpirationInterval = 0`, turn EdDSA key rotation off. Set either only if the user accepts that a lost key strands installed copies.
- Rotate only when needed: a new Developer ID certificate or a lost EdDSA key.

If the private key is lost and these conditions are not met, existing users can only update by downloading the app manually. Explain this before generating a new key.

## CI

Prefer signing on a trusted Mac. In CI, store the private key in the CI secret store and pass it on standard input, never as an argument (`-s` is deprecated) and never echoed to the log:

```sh
printf '%s' "$SPARKLE_PRIVATE_KEY" | generate_appcast --ed-key-file - /path/to/updates
```

Notarize in CI with an App Store Connect API key stored as a secret, written to a temporary `.p8` file with restricted permissions and deleted after use.

## Signed feeds

`SURequireSignedFeed` stops an attacker who controls the update server from changing what users see (versions, notes, links). It requires `SUVerifyUpdateBeforeExtraction`. Turn on `SURequireFeedBundleIdentifier` with it, as Sparkle recommends since 2.11: one EdDSA key can sign several apps, and this ties the feed to one of them. Every appcast or release-notes edit must be re-signed. Sign the feed too when the app takes `.pkg` updates or enables JavaScript in release notes. Recommend them when the user can reliably keep the key; otherwise explain the trade-off.

## Transport and dependencies

- HTTPS for the feed, archives, and release notes (App Transport Security blocks HTTP).
- Use Sparkle's latest stable release, 2.11.2 or later, never a beta. Its GitHub security advisories list the versions each vulnerability affects.
- Sign every release with Developer ID. In an app without a Team ID (ad-hoc signed or unsigned), Sparkle's installer cannot tell which process talks to it. 2.11.2 fixes the attack that this allowed (GHSA-x8vx-9cjg-vr2f), with one limit: an app updated with administrator rights must be in a folder that only administrators can change, such as `/Applications`.
- Report Sparkle security problems through its GitHub Security tab, not public issues.

Sources:
- https://sparkle-project.org/documentation/#3-segue-for-security-concerns
- https://github.com/sparkle-project/Sparkle/security/advisories
- https://sparkle-project.org/documentation/security-and-reliability/
- https://sparkle-project.org/documentation/customization/
- https://sparkle-project.org/documentation/upgrading/
- https://sparkle-project.org/documentation/app-transport-security/
- `generate_keys -h`, `generate_appcast -h`
