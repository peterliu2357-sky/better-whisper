#!/bin/bash
# Takes the pictures of Home and Help in docs/screenshots, in light and in dark.
#   BW_E2E_DEVICE="iPhone Duo" scripts/screenshots.sh studio duo-closed
# writes docs/screenshots/studio/duo-closed-{home-off,recording,home-last-dictation,help}-{light,dark}.png
# The app must be set up on that simulator already (scripts/e2e.sh does that). The last dictation
# shown in the app is replaced by the test sentence. A script cannot fold or unfold the iPhone Duo:
# hold it the way the pictures are wanted before running this.
set -uo pipefail
cd "$(dirname "$0")/.."
SET="${1:?which set, e.g. studio}"
NAME="${2:?a name for how the phone is held, e.g. duo-closed}"
DEVICE="${BW_E2E_DEVICE:-iPhone Duo}"
BUNDLE=com.peterliu.wisper
OUT="$PWD/build/screenshots"
DEST="$PWD/docs/screenshots/$SET"
mkdir -p "$DEST"

UDID=$(xcrun simctl list devices available | grep -F "$DEVICE (" | head -1 | sed -E 's/.*\(([0-9A-F-]{36})\).*/\1/')
[ -n "$UDID" ] || { echo "No simulator named $DEVICE"; exit 2; }
xcrun simctl bootstatus "$UDID" -b >/dev/null
xcrun simctl status_bar "$UDID" override --time "9:41" >/dev/null 2>&1
trap 'xcrun simctl ui "$UDID" appearance light; xcrun simctl status_bar "$UDID" clear >/dev/null 2>&1' EXIT

xcodegen generate >/dev/null
BUILD=(xcodebuild -project BetterWisper.xcodeproj -scheme BetterWisperE2E
  -destination "platform=iOS Simulator,id=$UDID" -derivedDataPath build/dd)
"${BUILD[@]}" build-for-testing > build/screenshots-build.log 2>&1 || { grep -E "error:|BUILD" build/screenshots-build.log; exit 1; }
xcrun simctl terminate "$UDID" "$BUNDLE" >/dev/null 2>&1
xcrun simctl install "$UDID" build/dd/Build/Products/Debug-iphonesimulator/BetterWisper.app

STATUS=0
for MODE in light dark; do
  rm -rf "$OUT/$MODE"; mkdir -p "$OUT/$MODE"
  xcrun simctl terminate "$UDID" "$BUNDLE" >/dev/null 2>&1
  # Home with no dictation yet: the last one is part of what the app last said about itself.
  GROUP=$(xcrun simctl get_app_container "$UDID" "$BUNDLE" groups 2>/dev/null | awk '{print $2}' | head -1)
  [ -n "$GROUP" ] && rm -f "$GROUP/Dictation/status.json"
  xcrun simctl ui "$UDID" appearance "$MODE"
  TEST_RUNNER_BW_E2E_DIR="$OUT/$MODE" \
  TEST_RUNNER_BW_E2E_SHOTS="$OUT/$MODE" \
  TEST_RUNNER_BW_E2E_AUDIO_FILE="$PWD/AppTests/mixed.wav" \
  "${BUILD[@]}" test-without-building -only-testing:BetterWisperE2E/ScreenshotE2ETests > "$OUT/$MODE/xcodebuild.log" 2>&1 || STATUS=1
  grep -E "Test Case .*(passed|failed)|error:|XCTAssert" "$OUT/$MODE/xcodebuild.log"
  for STATE in home-off recording home-last-dictation help; do
    # Of an iPhone Duo's two screens the dark one makes the smaller file.
    SHOT=$(ls -S "$OUT/$MODE/$STATE"-screen*.png 2>/dev/null | head -1)
    [ -n "$SHOT" ] && cp "$SHOT" "$DEST/$NAME-$STATE-$MODE.png" || { echo "No picture of $STATE in $MODE"; STATUS=1; }
  done
done
echo "Pictures in $DEST"
exit $STATUS
