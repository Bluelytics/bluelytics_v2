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

# The newest Apple Watch simulator installed (the largest one of that runtime).
watch_simulator() {
  xcrun simctl list devices available -j | python3 -c '
import json, sys
devices = json.load(sys.stdin)["devices"]
best = None
for runtime, items in devices.items():
    if "watchOS" not in runtime:
        continue
    version = tuple(int(p) for p in runtime.rsplit("watchOS-", 1)[-1].split("-") if p.isdigit())
    for d in items:
        if d.get("isAvailable") and d["name"].startswith("Apple Watch"):
            rank = (version, "Ultra" in d["name"], d["name"])
            if best is None or rank > best[0]:
                best = (rank, d["udid"])
if best is None:
    sys.exit("no Apple Watch simulator is installed")
print(best[1])
'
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

watch_app() {
  local id app out
  id=$(watch_simulator)
  out="$SHOTS/watch"
  mkdir -p "$out"
  xcodebuild build \
    -project "$PROJECT" -scheme BluelyticsWatch \
    -destination "id=$id" \
    -derivedDataPath "$DERIVED" \
    CODE_SIGNING_ALLOWED=NO
  app="$DERIVED/Build/Products/Debug-watchsimulator/BluelyticsWatch.app"
  xcrun simctl boot "$id" 2>/dev/null || true
  xcrun simctl bootstatus "$id" -b
  xcrun simctl status_bar "$id" override --time 9:41 2>/dev/null || true
  xcrun simctl install "$id" "$app"
  # The app reads the live API: the screenshots show the day's rates.
  for lang in es en; do
    xcrun simctl terminate "$id" com.bluelytics.mobile.watchkitapp 2>/dev/null || true
    xcrun simctl launch "$id" com.bluelytics.mobile.watchkitapp -AppleLanguages "($lang)" -AppleLocale "$lang"
    sleep 12
    xcrun simctl io "$id" screenshot "$out/$lang-blue.png"
  done
  echo "watch screenshots: $out"
}

case "${1:-all}" in
  core) core ;;
  test) test_app ;;
  build) build_device ;;
  watch) watch_app ;;
  all) core; test_app; build_device; watch_app ;;
  *) echo "usage: $0 [core|test|build|watch|all]" >&2; exit 2 ;;
esac
