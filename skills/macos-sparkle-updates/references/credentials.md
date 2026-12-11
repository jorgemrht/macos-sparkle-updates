# Notarization credentials

`notarytool` reads credentials from a Keychain profile. The user creates the profile once, in their own terminal; the agent only refers to it by name (`--keychain-profile PROFILE_NAME`).

## Rules

- Never ask for an app-specific password, and never put `--password` in a command. When `--apple-id` and `--team-id` are given without `--password`, `notarytool` asks for it through a secure prompt (see `xcrun notarytool store-credentials --help`).
- For an App Store Connect API key, ask only for the profile name, key ID, issuer ID (team keys only), and the local path to the `.p8` file. Never read, print, or copy the file's contents.
- Do not run `store-credentials` yourself. Give the user the command with discovered values filled in and the rest as UPPERCASE placeholders, and wait for them to confirm that validation succeeded (validation is on by default).
- If secure entry or a user-managed key file is not possible, stop. Never fall back to a secret in source, a script, an environment variable dump, a command argument, or chat.

## Option A: Apple Account with an app-specific password

Requires two-factor authentication on the Apple Account. The user creates the app-specific password at account.apple.com > Sign-In and Security > App-Specific Passwords. Changing the Apple Account password revokes all app-specific passwords, so the profile must then be recreated.

```sh
xcrun notarytool store-credentials "PROFILE_NAME" \
  --apple-id "APPLE_ACCOUNT_EMAIL" \
  --team-id "TEAM_ID"
```

## Option B: App Store Connect API key

Team key (include the issuer):

```sh
xcrun notarytool store-credentials "PROFILE_NAME" \
  --key "/absolute/path/to/AuthKey_KEY_ID.p8" \
  --key-id "KEY_ID" \
  --issuer "ISSUER_ID"
```

Individual key (omit the issuer):

```sh
xcrun notarytool store-credentials "PROFILE_NAME" \
  --key "/absolute/path/to/AuthKey_KEY_ID.p8" \
  --key-id "KEY_ID"
```

Use the profile as `--keychain-profile PROFILE_NAME` with `notarytool submit` and `notarytool log` ([release.md](release.md#notarize)).

Sources:
- https://developer.apple.com/documentation/security/customizing-the-notarization-workflow
- https://support.apple.com/102654
- `xcrun notarytool store-credentials --help`
