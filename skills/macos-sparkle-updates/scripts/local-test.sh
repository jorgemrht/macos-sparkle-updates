#!/usr/bin/env bash
# Tests a Sparkle update on this Mac before anything is published.
#
# From one built app it makes build N and build N+1 with a throwaway EdDSA key and a feed at
# http://localhost, where it serves N+1. The project, its real key, and the user's own copy of the app
# are never changed. The copies share that app's settings, so `stop` puts Sparkle's settings back.
#
# Usage:
#   local-test.sh start APP [--tools BIN]   prepare the builds, the feed, and the server; prints DIR
#   local-test.sh auto DIR        update N to N+1 with no clicks, then refuse a tampered archive and feed
#   local-test.sh open DIR MODE   open a fresh copy of build N to look at what the app shows. MODE:
#       manual     no scheduled checks: choose "Check for Updates…"
#       now        scheduled check at launch: Sparkle's own alert
#       soon       scheduled check about 30 s after launch: switch to another app and wait for the reminders
#       download   the update downloads on its own: "Restart to Update", or install on quit
#   local-test.sh tamper DIR archive|feed    change what is served; `restore DIR` puts it back
#   local-test.sh stop DIR        put the settings back, stop the server, delete DIR
#
#   APP    a Release build of the app with Sparkle in it, signed with Apple Development or ad hoc
#   BIN    the folder with generate_appcast (default: the one Xcode resolved for the app's Sparkle version)
set -euo pipefail

usage() { sed -n '/^# Usage/,/^set/{/^#/s/^# \{0,1\}//p;}' "$0" >&2; exit 2; }
die() { echo "error: $*" >&2; exit 1; }
value() { plutil -extract "$1" raw "$2" 2>/dev/null || true; }

# The settings a test changes: Sparkle's own keys, and the version the app's reminders last notified.
sparkle_keys() { # PLIST
  plutil -convert xml1 -o - "$1" | sed -nE 's/^\t<key>((SU[A-Z]|UpdateReminders)[A-Za-z]*)<\/key>$/\1/p'
}
forget_sparkle_keys() {
  local key now="$dir/now.plist"
  defaults export "$domain" "$now"
  for key in $(sparkle_keys "$now"); do defaults delete "$domain" "$key" >/dev/null 2>&1 || true; done
}

load() {
  dir=${1:-}
  [ -n "$dir" ] && [ -f "$dir/state" ] || die "no test in '${dir}': run start first"
  # shellcheck disable=SC1091 # Written by start, with %q.
  . "$dir/state"
}

start() {
  local app="" tools="" info identifier sparkle candidate key public build next number output
  while [ $# -gt 0 ]; do
    case $1 in
      --tools) tools=${2:?}; shift 2 ;;
      -*) usage ;;
      *) app=${1%/}; shift ;;
    esac
  done
  info="$app/Contents/Info.plist"
  [ -f "$info" ] || die "give a built .app"
  executable=$(value CFBundleExecutable "$info")
  identifier=$(value CFBundleIdentifier "$info")
  domain=$(value SUDefaultsDomain "$info"); domain=${domain:-$identifier}
  sparkle=$(value CFBundleShortVersionString "$app/Contents/Frameworks/Sparkle.framework/Resources/Info.plist")
  [ -n "$sparkle" ] || die "$app has no Sparkle.framework"
  number=$(value CFBundleVersion "$info")
  case ${number##*.} in '' | *[!0-9]*) die "CFBundleVersion '$number' is not numeric" ;; esac
  next=$((10#${number##*.} + 1))
  [ "$number" = "${number##*.}" ] || next="${number%.*}.$next"
  identity=$(codesign -dvv "$app" 2>&1 | sed -n 's/^Authority=//p' | head -1 || true)
  case $identity in
    "Developer ID"*) die "signed with Developer ID, so installed copies could accept the test build: sign it with Apple Development or ad hoc" ;;
  esac
  [ -z "$(lsappinfo find "bundleid=$identifier")" ] || die "the app is running: quit it first, the test shares its settings"

  if [ -z "$tools" ]; then
    for candidate in "$HOME"/Library/Developer/Xcode/DerivedData/*/SourcePackages/artifacts/sparkle/Sparkle \
      "$(dirname "$app")"/../../../SourcePackages/artifacts/sparkle/Sparkle; do
      [ "$(value CFBundleShortVersionString "$candidate"/Sparkle.xcframework/macos-*/Sparkle.framework/Resources/Info.plist)" = "$sparkle" ] || continue
      tools="$candidate/bin"
    done
  fi
  [ -x "$tools/generate_appcast" ] || die "no generate_appcast of Sparkle $sparkle found: give its folder with --tools"

  # One test per app, in a folder macOS does not clean up: it holds the only copy of the settings to put back.
  dir="$HOME/Library/Application Support/sparkle-local-test/$identifier"
  [ ! -e "$dir" ] || die "an earlier test of this app was not stopped. Run: $0 stop '$dir'"
  mkdir -p "$dir/feed" "$dir/run" "$dir/n" "$dir/next" "$dir/home"
  trap 'rm -rf "$dir"' EXIT # Until everything is ready: nothing outside this folder has changed.
  chmod 700 "$dir"
  name=$(basename "$app")

  # A key that signs nothing else: an archive signed with the real one is an update every installed copy accepts.
  cat >"$dir/make-key.swift" <<'SWIFT'
import CryptoKit
import Foundation
let key = Curve25519.Signing.PrivateKey()
try key.rawRepresentation.base64EncodedString().write(toFile: CommandLine.arguments[1], atomically: true, encoding: .utf8)
print(key.publicKey.rawRepresentation.base64EncodedString())
SWIFT
  key="$dir/throwaway-key"
  public=$(umask 077 && xcrun swift "$dir/make-key.swift" "$key")
  port=$(python3 -c 'import socket; s = socket.socket(); s.bind(("localhost", 0)); print(s.getsockname()[1])')

  # Two builds that differ only in their build number, signed like the original.
  for build in n next; do
    ditto "$app" "$dir/$build/$name"
    plutil -replace SUPublicEDKey -string "$public" "$dir/$build/$name/Contents/Info.plist"
    plutil -replace SUFeedURL -string "http://localhost:$port/appcast.xml" "$dir/$build/$name/Contents/Info.plist"
    [ "$build" = n ] || plutil -replace CFBundleVersion -string "$next" "$dir/next/$name/Contents/Info.plist"
    output=$(codesign -f -s "${identity:--}" --preserve-metadata=identifier,entitlements,flags "$dir/$build/$name" 2>&1) ||
      die "the test build cannot be signed as '${identity:-ad hoc}': $output"
  done
  output=$(codesign --verify --deep --strict "$dir/next/$name" 2>&1) || die "the test build's signature is not valid: $output"

  archive="Update-$next.zip"
  ditto -c -k --sequesterRsrc --keepParent "$dir/next/$name" "$dir/feed/$archive"
  echo "Local test: build $number to build $next." >"$dir/feed/Update-$next.md"
  # CFFIXED_USER_HOME keeps the tool's cache in this folder.
  CFFIXED_USER_HOME="$dir/home" "$tools/generate_appcast" --ed-key-file "$key" \
    --download-url-prefix "http://localhost:$port/" -o "$dir/feed/appcast.xml" "$dir/feed"
  grep -q 'sparkle:edSignature' "$dir/feed/appcast.xml" || die "generate_appcast did not sign the update"
  mkdir "$dir/good" && cp "$dir/feed/$archive" "$dir/feed/appcast.xml" "$dir/good/"

  defaults export "$domain" "$dir/before.plist"
  number_n=$number number_next=$next
  # Python logs each request: it shows whether the app asked this server.
  nohup python3 -m http.server "$port" --bind localhost --directory "$dir/feed" >"$dir/server.log" 2>&1 &
  server=$!
  for field in dir name executable domain archive number_n number_next server; do
    printf '%s=%q\n' "$field" "${!field}"
  done >"$dir/state"
  trap - EXIT

  echo "Ready: build $number to $next, Sparkle $sparkle, signed as '${identity:-ad hoc}', served at http://localhost:$port/appcast.xml"
  echo "DIR=$dir"
}

# Only copies that run from the test's own folder, and Sparkle's helpers inside them.
quit_copies() {
  local waited=0
  pkill -f "^$dir/run/" 2>/dev/null || true
  while pgrep -fq "^$dir/run/"; do
    waited=$((waited + 1))
    [ "$waited" -lt 50 ] || pkill -9 -f "^$dir/run/" 2>/dev/null || true
    sleep 0.2
  done
}

fresh() { # MODE
  local interval
  quit_copies
  rm -rf "$dir/run/$name"
  ditto "$dir/n/$name" "$dir/run/$name"
  forget_sparkle_keys
  defaults write "$domain" SUEnableAutomaticChecks -bool "$([ "$1" = manual ] && echo NO || echo YES)"
  defaults write "$domain" SUAutomaticallyUpdate -bool "$([ "$1" = download ] && echo YES || echo NO)"
  if [ "$1" = soon ]; then
    interval=$(value SUScheduledCheckInterval "$dir/n/$name/Contents/Info.plist"); interval=${interval%%.*}
    defaults write "$domain" SULastCheckTime -date "$(date -u -v-"${interval:-86400}"S -v+30S '+%Y-%m-%d %H:%M:%S +0000')"
  fi
}

installed() { value CFBundleVersion "$dir/run/$name/Contents/Info.plist"; }
requests() { grep -cE "GET /$1[ ?]" "$dir/server.log" || true; }

# Runs build N until it has asked for the update, lets Sparkle prepare it, and quits it.
run_and_quit() { # FILE_TO_WAIT_FOR
  local before pid waited=0
  before=$(requests "$1")
  fresh download
  "$dir/run/$name/Contents/MacOS/$executable" >"$dir/app.log" 2>&1 &
  pid=$!
  disown
  while [ "$(requests "$1")" = "$before" ] && [ "$waited" -lt 40 ] && kill -0 "$pid" 2>/dev/null; do
    sleep 1; waited=$((waited + 1))
  done
  asked=$([ "$(requests "$1")" = "$before" ] && echo no || echo yes)
  [ "$asked" = no ] || sleep "${SETTLE_SECONDS:-10}"
  running=$(kill -0 "$pid" 2>/dev/null && echo yes || echo no)
  kill "$pid" 2>/dev/null || true
  waited=0
  while kill -0 "$pid" 2>/dev/null; do
    waited=$((waited + 1))
    [ "$waited" -lt 50 ] || kill -9 "$pid" 2>/dev/null || true
    sleep 0.2
  done
}
wait_for_build() { # VERSION SECONDS
  local waited=0
  while [ "$(installed)" != "$1" ] && [ "$waited" -lt "$2" ]; do sleep 1; waited=$((waited + 1)); done
  [ "$(installed)" = "$1" ]
}

auto() {
  local failed=0
  ok() { echo "  PASS  $1"; }
  bad() { echo "  FAIL  $1"; failed=1; }
  if [ "$(value SUAllowsAutomaticUpdates "$dir/n/$name/Contents/Info.plist")" = false ]; then
    die "the app sets SUAllowsAutomaticUpdates to NO, so it never updates without a click: use open DIR manual"
  fi
  restore
  run_and_quit "$archive"
  if [ "$running" = no ]; then
    bad "the app launches and stays open"
    head -4 "$dir/app.log" | cut -c1-200 | sed 's/^/        /'
    return 1
  fi
  if [ "$asked" = no ]; then
    bad "the app asks the local feed for the update"
    if [ "$(requests appcast.xml)" = 0 ]; then
      echo "        It never read the local feed. It may choose its feed in feedURLString(for:), be sandboxed"
      echo "        without network access, or not start Sparkle: see $dir/app.log and Console."
    else
      echo "        It read the feed and did not take the update: see Console, filtered by \"Sparkle\"."
    fi
    return 1
  fi
  ok "the app asks the local feed for the update"
  if wait_for_build "$number_next" 30; then ok "build $number_n becomes $number_next when it quits"
  else bad "build $number_n becomes $number_next when it quits (found: $(installed))"; fi

  tamper archive
  run_and_quit "$archive"
  if [ "$asked" = yes ] && ! wait_for_build "$number_next" 10; then ok "a tampered archive is refused"
  else bad "a tampered archive is refused (asked for it: $asked, build now: $(installed))"; fi
  restore

  if [ "$(value SURequireSignedFeed "$dir/n/$name/Contents/Info.plist")" = true ]; then
    tamper feed
    run_and_quit appcast.xml
    if [ "$asked" = yes ] && ! wait_for_build "$number_next" 10; then ok "a tampered feed is refused"
    else bad "a tampered feed is refused (asked for it: $asked, build now: $(installed))"; fi
    restore
  else
    echo "  note  the feed is not signed (no SURequireSignedFeed), so only the archive is protected"
  fi
  return "$failed"
}

tamper() {
  case ${1:-} in
    archive) printf 'tampered' | dd of="$dir/feed/$archive" bs=1 seek=2000 conv=notrunc 2>/dev/null ;;
    feed) sed -i '' 's/<title>/<title>Changed /' "$dir/feed/appcast.xml" ;;
    *) usage ;;
  esac
}
restore() { cp "$dir/good/$archive" "$dir/good/appcast.xml" "$dir/feed/"; }

stop() {
  local key
  [ -f "$dir/before.plist" ] || die "$dir/before.plist, the copy of the settings, is gone: nothing was changed"
  quit_copies
  # Only the server this test started: the number may belong to something else by now.
  if ps -ww -p "$server" -o command= 2>/dev/null | grep -qF "$dir/feed"; then kill "$server"; fi
  forget_sparkle_keys
  for key in $(sparkle_keys "$dir/before.plist"); do
    defaults write "$domain" "$key" "$(plutil -extract "$key" xml1 -o - "$dir/before.plist")"
  done
  rm -rf "$dir"
  rmdir "$(dirname "$dir")" 2>/dev/null || true
  echo "Sparkle's settings in $domain are as they were, and the test is deleted."
}

[ $# -gt 1 ] || usage
command=$1; shift
case $command in
  start) start "$@" ;;
  auto) load "$1"; auto ;;
  open)
    load "$1"
    case ${2:-} in manual | now | soon | download) ;; *) usage ;; esac
    fresh "$2"
    open -n "$dir/run/$name"
    ;;
  tamper) load "$1"; tamper "${2:-}" ;;
  restore) load "$1"; restore ;;
  stop) load "$1"; stop ;;
  *) usage ;;
esac
