#!/usr/bin/env bash
# Builds and tests the iOS app. Needs macOS with Xcode 16 or later.
#
#   tool/ci.sh core     # the BluelyticsCore package's tests (also runs on Linux, see README)
#   tool/ci.sh test     # the app's tests on an iPhone simulator; screenshots in build/screenshots/
#   tool/ci.sh build    # a device build without signing, as a compile check (with the watch app
#                       # and both widget extensions, which the app embeds)
#   tool/ci.sh watch    # the watch app on an Apple Watch simulator; screenshots in build/screenshots/watch/
#   tool/ci.sh all      # the four, in that order
set -euo pipefail
cd "$(dirname "$0")/.."

PROJECT=Bluelytics.xcodeproj
SCHEME=Bluelytics
DERIVED=build/DerivedData
SHOTS=${SNAPSHOT_DIR:-$PWD/build/screenshots}

# The newest iPhone simulator installed, by its identifier.
simulator() {
  xcrun simctl list devices available -j | python3 -c '
import json, sys
devices = json.load(sys.stdin)["devices"]
best = None
for runtime, items in devices.items():
    if "iOS" not in runtime:
        continue
    version = tuple(int(p) for p in runtime.rsplit("iOS-", 1)[-1].split("-") if p.isdigit())
    for d in items:
        if d.get("isAvailable") and d["name"].startswith("iPhone"):
            if best is None or version > best[0]:
                best = (version, d["udid"], d["name"])
if best is None:
    sys.exit("no iPhone simulator is installed")
print(best[1])
'
}

# An Apple Watch simulator of the newest runtime installed: the largest one, or with `small` the
# smallest (to check that the pages fit).
watch_simulator() {
  xcrun simctl list devices available -j | python3 -c '
import json, re, sys
small = len(sys.argv) > 1 and sys.argv[1] == "small"
devices = json.load(sys.stdin)["devices"]
best = None
for runtime, items in devices.items():
    if "watchOS" not in runtime:
        continue
    version = tuple(int(p) for p in runtime.rsplit("watchOS-", 1)[-1].split("-") if p.isdigit())
    for d in items:
        size = re.search(r"\((\d+)mm\)", d["name"])
        if d.get("isAvailable") and d["name"].startswith("Apple Watch") and size:
            mm = int(size.group(1))
            rank = (version, -mm if small else mm)
            if best is None or rank > best[0]:
                best = (rank, d["udid"])
if best is None:
    sys.exit("no Apple Watch simulator is installed")
print(best[1])
' "${1:-large}"
}

core() {
  (cd BluelyticsCore && swift test)
}

test_app() {
  local id
  id=$(simulator)
  mkdir -p "$SHOTS"
  # Variables prefixed TEST_RUNNER_ reach the test process without the prefix.
  TEST_RUNNER_SNAPSHOT_DIR="$SHOTS" xcodebuild test \
    -project "$PROJECT" -scheme "$SCHEME" \
    -destination "id=$id" \
    -derivedDataPath "$DERIVED" \
    CODE_SIGNING_ALLOWED=NO
  echo "screenshots: $SHOTS"
}

build_device() {
  xcodebuild build \
    -project "$PROJECT" -scheme "$SCHEME" \
    -configuration Release \
    -destination 'generic/platform=iOS' \
    -derivedDataPath "$DERIVED" \
    CODE_SIGNING_ALLOWED=NO
}

# Launches the watch app with the given arguments and saves what is on screen.
watch_shot() {
  local id=$1 file=$2 wait=$3 pid
  shift 3
  xcrun simctl terminate "$id" com.bluelytics.mobile.watchkitapp 2>/dev/null || true
  sleep 1
  # Prints `com.bluelytics.mobile.watchkitapp: <pid>`; a simulator's processes are the Mac's.
  pid=$(xcrun simctl launch "$id" com.bluelytics.mobile.watchkitapp "$@" | awk '{ print $NF }')
  sleep "$wait"
  xcrun simctl io "$id" screenshot "$file"
  # What the app logged in this launch (see `log` in Watch/BluelyticsWatchApp.swift).
  xcrun simctl spawn "$id" log show --last "$((wait + 2))s" --style compact \
    --predicate 'subsystem == "com.bluelytics.mobile.watch"' 2>/dev/null | tail -6 || true
  if ! kill -0 "$pid" 2>/dev/null; then
    echo "error: the watch app (pid $pid) was not running when $file was taken" >&2
    WATCH_DIED=1
  fi
}

watch_boot() {
  local id=$1 app=$2
  xcrun simctl boot "$id" 2>/dev/null || true
  xcrun simctl bootstatus "$id" -b
  xcrun simctl install "$id" "$app"
}

watch_app() {
  local id small app out lang
  id=$(watch_simulator)
  out="$SHOTS/watch"
  mkdir -p "$out"
  xcodebuild build \
    -project "$PROJECT" -scheme BluelyticsWatch \
    -destination "id=$id" \
    -derivedDataPath "$DERIVED" \
    CODE_SIGNING_ALLOWED=NO
  app="$DERIVED/Build/Products/Debug-watchsimulator/BluelyticsWatch.app"
  watch_boot "$id" "$app"
  # The app reads the live API: the screenshots show the day's rates.
  for lang in es en; do
    set -- -AppleLanguages "($lang)" -AppleLocale "$lang"
    watch_shot "$id" "$out/$lang-1-blue.png" 12 "$@"
    watch_shot "$id" "$out/$lang-2-oficial-buy.png" 7 "$@" -startPage oficial -side buy
    watch_shot "$id" "$out/$lang-3-euro-average.png" 7 "$@" -startPage blueSecond -side average
    watch_shot "$id" "$out/$lang-4-converter.png" 10 "$@" -startPage converter
  done
  # The fullest pages once more on the smallest watch, where they must still fit.
  small=$(watch_simulator small)
  if [ "$small" != "$id" ]; then
    watch_boot "$small" "$app"
    watch_shot "$small" "$out/small-es-1-blue.png" 12 -AppleLanguages "(es)" -AppleLocale es
    watch_shot "$small" "$out/small-es-4-converter.png" 10 -AppleLanguages "(es)" -AppleLocale es -startPage converter
  fi
  echo "watch screenshots: $out"
  # A crash on any page fails the step, with the reports in the log.
  local report found=0
  for report in "$HOME"/Library/Logs/DiagnosticReports/BluelyticsWatch*; do
    [ -e "$report" ] || continue
    found=1
    echo "== $report"
    head -120 "$report"
  done
  if [ "$found" = 1 ] || [ "${WATCH_DIED:-0}" = 1 ]; then
    echo "error: the watch app crashed or quit during the screenshots" >&2
    return 1
  fi
}

case "${1:-all}" in
  core) core ;;
  test) test_app ;;
  build) build_device ;;
  watch) watch_app ;;
  all) core; test_app; build_device; watch_app ;;
  *) echo "usage: $0 [core|test|build|watch|all]" >&2; exit 2 ;;
esac
