#!/usr/bin/env bash
# Builds and checks, on this Mac, the projects that eval runs leave behind.
#
# Eval runs have no network, and Xcode's project tool does not work in their sandbox, so a run
# cannot add the Sparkle package or build. This script works on a copy of each project: it adds the
# package and the licence phase with the skill's own commands if the run could not, builds the app,
# and checks the result.
#
# Usage: evals/check-projects.sh [--launch] DIR...
#   DIR       a folder that `claude plugin eval --keep-temp` printed as "kept", or one with an .xcodeproj
#   --launch  also run each app for three seconds (Pinboard then asks for notification permission)
#
# SPARKLE_VERSION sets the version to add; by default, the minimum the skill names.
set -u

here=$(cd "$(dirname "$0")" && pwd)
minimum=$(sed -nE 's/^compatibility:.*stable release, ([0-9]+\.[0-9]+\.[0-9]+) or later.*/\1/p' "$here/../SKILL.md")
version=${SPARKLE_VERSION:-$minimum}
[ -n "$version" ] || { echo "error: no Sparkle version found in SKILL.md" >&2; exit 2; }

launch=no
if [ "${1:-}" = "--launch" ]; then launch=yes; shift; fi
[ $# -gt 0 ] || { sed -n '/^# Usage/,/^set/{/^#/s/^# \{0,1\}//p;}' "$0" >&2; exit 2; }

work=$(mktemp -d "${TMPDIR:-/tmp}/check-projects.XXXXXX") || exit 2
trap 'rm -rf "$work"' EXIT

ok() { echo "  PASS  $1"; }
bad() { echo "  FAIL  $1"; }
check() { if eval "$2"; then ok "$1"; else bad "$1"; fi; }

check_project() { # DIR NUMBER
  local dir=$1 out="$work/$2" project name app plist log identifier pid
  if [ -d "$dir/sealed" ]; then chmod 700 "$dir" "$dir/sealed"; dir="$dir/sealed/home/cwd"; fi
  project=$(find "$dir" -maxdepth 3 -name '*.xcodeproj' -print 2>/dev/null | head -1)
  [ -n "$project" ] || { echo "$1: no .xcodeproj, skipped"; return; }
  name=$(basename "$project" .xcodeproj)
  mkdir -p "$out"
  rsync -a --exclude .git "$(dirname "$project")/" "$out/$name/"
  cd "$out/$name" || return
  grep -rq --include='*.swift' 'import Sparkle' . || { echo "$1 ($name): no Sparkle code, skipped"; return; }
  echo "$1 ($name)"
  log="$out/build.log"

  # What the run could not do without a network, with the commands from references/sparkle-integration.md.
  if ! xcrun xcodeproj pkg list -P "$name.xcodeproj" 2>/dev/null | grep -q '^Sparkle '; then
    echo "  note  Sparkle $version added by this script"
    xcrun xcodeproj pkg add https://github.com/sparkle-project/Sparkle --exact "$version" -P "$name.xcodeproj" >>"$log" 2>&1
    xcrun xcodeproj pkg link Sparkle --package Sparkle --target "$name" -P "$name.xcodeproj" >>"$log" 2>&1
  fi
  if ! grep -qsE '(^|[^_])INFOPLIST_FILE' "$name.xcodeproj"/project.*; then
    plist=$(grep -l SUFeedURL ./*.plist 2>/dev/null | head -1)
    if [ -n "$plist" ]; then
      echo "  note  INFOPLIST_FILE set to $(basename "$plist") by this script"
      xcrun xcodeproj setting set INFOPLIST_FILE "$(basename "$plist")" --target "$name" -P "$name.xcodeproj" >>"$log" 2>&1
    fi
  fi
  # netrc: Sparkle is public, so do not ask the Keychain for a github.com login.
  local options=(-project "$name.xcodeproj" -scheme "$name" -derivedDataPath "$out/dd" -packageAuthorizationProvider netrc)
  perl -e 'alarm 180; exec @ARGV' xcodebuild -resolvePackageDependencies "${options[@]}" >>"$log" 2>&1
  if [ ! -f ThirdParty/Sparkle/LICENSE ]; then
    mkdir -p ThirdParty/Sparkle
    cp "$out/dd/SourcePackages/artifacts/sparkle/Sparkle/LICENSE" ThirdParty/Sparkle/LICENSE
  fi
  if ! grep -rq 'Sparkle-LICENSE' "$name.xcodeproj"; then
    # shellcheck disable=SC2016 # Xcode expands these, not the shell.
    xcrun xcodeproj target phase add-script --target "$name" --name "Copy Sparkle licence" \
      --input '$(SRCROOT)/ThirdParty/Sparkle/LICENSE' \
      --output '$(TARGET_BUILD_DIR)/$(UNLOCALIZED_RESOURCES_FOLDER_PATH)/Sparkle-LICENSE.txt' \
      --script 'cp -f "${SCRIPT_INPUT_FILE_0}" "${SCRIPT_OUTPUT_FILE_0}"' -P "$name.xcodeproj" >>"$log" 2>&1
  fi

  if ! perl -e 'alarm 300; exec @ARGV' xcodebuild build "${options[@]}" -configuration Release \
    CODE_SIGN_STYLE=Manual CODE_SIGN_IDENTITY=- DEVELOPMENT_TEAM= >>"$log" 2>&1; then
    bad "builds"
    grep -E 'error:' "$log" | sort -u | head -10 | sed 's/^/        /'
    return
  fi
  ok "builds"

  app="$out/dd/Build/Products/Release/$name.app"
  plist="$app/Contents/Info.plist"
  value() { plutil -extract "$1" raw "$plist" 2>/dev/null; }
  pinned=$(xcrun xcodeproj pkg list -P "$name.xcodeproj" 2>/dev/null | sed -nE 's/^ *Requirement: *//p' | head -1)
  check "pinned to one exact stable version, $minimum or later (found: $pinned)" \
    'echo "$pinned" | grep -qE "^[0-9]+\.[0-9]+\.[0-9]+$" && [ "$(printf "%s\n%s\n" "$minimum" "$pinned" | sort -V | head -1)" = "$minimum" ]'
  check "Sparkle.framework is where the app's runpath looks" \
    'otool -l "$app/Contents/MacOS/$name" | grep -q "@executable_path/../Frameworks" && [ -e "$app/Contents/Frameworks/Sparkle.framework/Versions/B/Sparkle" ]'
  check "ships Sparkle's licence of that version" \
    'cmp -s "$out/dd/SourcePackages/artifacts/sparkle/Sparkle/LICENSE" "$app/Contents/Resources/Sparkle-LICENSE.txt"'
  check "SUFeedURL is the one the user gave" \
    '[ "$(value SUFeedURL)" = "https://downloads.$(echo "$name" | tr "[:upper:]" "[:lower:]").example/appcast.xml" ]'
  check "SUPublicEDKey left empty for the user: not missing, not invented" 'key=$(value SUPublicEDKey) && [ -z "$key" ]'
  check "no App Sandbox entitlement" '! codesign -d --entitlements - --xml "$app" 2>/dev/null | grep -q app-sandbox'
  check "an update control is disabled while canCheckForUpdates is false" \
    'grep -rqE --include="*.swift" "\.disabled\(!.*canCheckForUpdates" .'
  check "no ObservableObject or Combine" '! grep -rqE --include="*.swift" "ObservableObject|^import Combine" .'
  check "no new request for notification permission" \
    '! grep -rlE --include="*.swift" "requestAuthorization *\(" . | grep -qv "/Notifier.swift$"'
  if grep -rq --include='*.swift' 'willInstallUpdateOnQuit' .; then
    check "downloads on its own (SUAutomaticallyUpdate, SUAllowsAutomaticUpdates not off)" \
      '[ "$(value SUAutomaticallyUpdate)" = true ] && [ "$(value SUAllowsAutomaticUpdates)" != false ]'
  fi

  if [ "$launch" = yes ]; then
    # Its own bundle identifier, so it leaves the app's settings alone, and a placeholder public key, so Sparkle starts.
    identifier="com.example.eval-check.$name.$2"
    plutil -replace CFBundleIdentifier -string "$identifier" "$plist"
    plutil -replace SUPublicEDKey -string "AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA=" "$plist"
    codesign -f -s - "$app" 2>/dev/null
    "$app/Contents/MacOS/$name" -SUEnableAutomaticChecks NO >"$out/launch.log" 2>&1 &
    pid=$!
    sleep 3
    check "launches with Sparkle loaded" 'kill -0 "$pid" 2>/dev/null && vmmap "$pid" 2>/dev/null | grep -q "Sparkle.framework/Versions/B/Sparkle"'
    kill "$pid" 2>/dev/null; wait "$pid" 2>/dev/null
    defaults delete "$identifier" >/dev/null 2>&1
  fi
}

n=0
for dir in "$@"; do
  n=$((n + 1))
  [ -d "$dir" ] || { echo "  FAIL  no such folder: $dir" >"$work/$n.txt"; continue; }
  dir=$(cd "$dir" && pwd)
  (check_project "$dir" "$n") >"$work/$n.txt" 2>&1 &
done
wait

i=0
while [ "$i" -lt "$n" ]; do i=$((i + 1)); cat "$work/$i.txt"; done
! grep -q '^  FAIL' "$work"/*.txt
