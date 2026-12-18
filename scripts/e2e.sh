#!/bin/bash
# Runs the end-to-end tests from a fresh install on a simulator.
#   scripts/e2e.sh                      all tests, audio from the bundled recording
#   BW_E2E_AUDIO=mic scripts/e2e.sh     the Mac speaks into the simulator's microphone (needs a quiet room and the volume up)
#   scripts/e2e.sh -only-testing:BetterWisperE2E/DictationE2ETests/testWaveformReactsToSound
# BW_E2E_DEVICE="Other Duo" runs them on that simulator and leaves every other one alone.
# BW_E2E_KEEP=1 keeps the installed app instead of starting fresh.
# A test cannot fold or turn the iPhone Duo. After the full run, hold it each of the other three ways
# (closed sideways, open upright, open sideways) and compare the keys there too:
#   BW_E2E_KEEP=1 BW_E2E_OUT=$PWD/build/e2e-open scripts/e2e.sh -only-testing:BetterWisperE2E/KeyGeometryE2ETests
set -uo pipefail
cd "$(dirname "$0")/.."
DEVICE="${BW_E2E_DEVICE:-iPhone Duo}"
BUNDLE=com.peterliu.wisper
OUT="${BW_E2E_OUT:-$PWD/build/e2e}"
rm -rf "$OUT"; mkdir -p "$OUT"
touch "$OUT/started"

UDID=$(xcrun simctl list devices available | grep -F "$DEVICE (" | head -1 | sed -E 's/.*\(([0-9A-F-]{36})\).*/\1/')
[ -n "$UDID" ] || { echo "No simulator named $DEVICE"; exit 2; }
xcrun simctl bootstatus "$UDID" -b >/dev/null

if [ -z "${BW_E2E_KEEP:-}" ]; then
  xcrun simctl terminate "$UDID" com.apple.Preferences >/dev/null 2>&1
  xcrun simctl uninstall "$UDID" "$BUNDLE" >/dev/null 2>&1
  xcrun simctl privacy "$UDID" reset all "$BUNDLE" >/dev/null 2>&1
  xcrun simctl privacy "$UDID" reset all "$BUNDLE.keyboard" >/dev/null 2>&1
  # Unlike a real iPhone, the simulator keeps a deleted app's keyboard in the keyboard list.
  xcrun simctl spawn "$UDID" defaults write -g AppleKeyboards -array "en_US@sw=QWERTY;hw=Automatic" "zh_Hans-Pinyin@sw=Pinyin-Simplified;hw=Automatic" "emoji@sw=Emoji"
  xcrun simctl spawn "$UDID" defaults delete com.apple.keyboard.preferences KeyboardLastUsed >/dev/null 2>&1
  xcrun simctl spawn "$UDID" defaults delete "$BUNDLE" >/dev/null 2>&1
fi

# Every run starts with the app not running, as after the phone has been idle for a while.
xcrun simctl terminate "$UDID" "$BUNDLE" >/dev/null 2>&1

# The tests ask for things only the Mac can do: speak out loud, signal the app's process, and
# end the keyboard's process so that every test meets a keyboard that has just started.
( while true; do
    if [ -f "$OUT/speak-request" ]; then
      say -v Tingting "我今天有一个 meeting，要 review 一下这个 feature。"
      rm -f "$OUT/speak-request"
    fi
    if [ -f "$OUT/signal-request" ]; then
      SIG=$(cat "$OUT/signal-request")
      PID=$(xcrun simctl spawn "$UDID" launchctl list | awk -v b="UIKitApplication:$BUNDLE[" 'index($3,b)==1 {print $1}')
      [ -n "$PID" ] && [ "$PID" != "-" ] && kill "-$SIG" "$PID"
      echo "$(date +%T) signal $SIG -> pid ${PID:-none}" >> "$OUT/signals.log"
      rm -f "$OUT/signal-request"
    fi
    if [ -f "$OUT/keyboard-restart-request" ]; then
      pkill -9 -f "$UDID/.*BetterWisperKeyboard.appex/BetterWisperKeyboard" && echo "$(date +%T) keyboard process ended" >> "$OUT/signals.log"
      rm -f "$OUT/keyboard-restart-request"
    fi
    if [ -f "$OUT/process-request" ]; then
      # "end Name" ends a keyboard's process, "ids Name" only looks; either way the test is told the process ids there were.
      read -r WHAT NAME < "$OUT/process-request"
      IDS=$(pgrep -f "$UDID/.*$NAME.appex/$NAME" | tr '\n' ' ')
      [ "$WHAT" = end ] && for ID in $IDS; do kill -9 "$ID"; done
      echo "$IDS" > "$OUT/process-reply"
      rm -f "$OUT/process-request"
    fi
    if [ -f "$OUT/keyboard-list-request" ]; then
      # "add id" puts a keyboard among the simulator's keyboards, "remove id" takes it out again.
      read -r WHAT ID < "$OUT/keyboard-list-request"
      LIST=$(xcrun simctl spawn "$UDID" defaults read -g AppleKeyboards | grep -v '^[()]' | sed -E 's/^ *"?//; s/"?,?$//' | grep -vxF "$ID")
      [ "$WHAT" = add ] && LIST="$LIST"$'\n'"$ID"
      echo "$LIST" | tr '\n' '\0' | xargs -0 xcrun simctl spawn "$UDID" defaults write -g AppleKeyboards -array
      rm -f "$OUT/keyboard-list-request"
    fi
    if [ -f "$OUT/probe-request" ]; then
      # What the keyboard wrote down about how long each key waited (debug builds only).
      PROBE=$(xcrun simctl get_app_container "$UDID" "$BUNDLE" groups 2>/dev/null | awk '{print $2}' | head -1)/Dictation/typing-probe.log
      cp "$PROBE" "$OUT/probe-reply" 2>/dev/null || : > "$OUT/probe-reply"
      rm -f "$OUT/probe-request"
    fi
    if [ -f "$OUT/keyboard-choice-request" ]; then
      xcrun simctl spawn "$UDID" defaults write com.apple.keyboard.preferences KeyboardLastUsedForLanguage -dict-add en_US "$(cat "$OUT/keyboard-choice-request")"
      rm -f "$OUT/keyboard-choice-request"
    fi
    sleep 0.1
  done ) &
HELPER=$!
trap 'kill $HELPER 2>/dev/null' EXIT

xcodegen generate >/dev/null
BUILD=(xcodebuild -project BetterWisper.xcodeproj -scheme BetterWisperE2E
  -destination "platform=iOS Simulator,id=$UDID" -derivedDataPath build/dd)
"${BUILD[@]}" build-for-testing > "$OUT/build.log" 2>&1 || { grep -E "error:|BUILD" "$OUT/build.log"; exit 1; }
# A UI test only installs the app when it launches it, so install what was just built.
xcrun simctl install "$UDID" build/dd/Build/Products/Debug-iphonesimulator/BetterWisper.app
xcrun simctl install "$UDID" build/dd/Build/Products/Debug-iphonesimulator/BetterWisperE2EField.app

TEST_RUNNER_BW_E2E_DIR="$OUT" \
TEST_RUNNER_BW_E2E_AUDIO="${BW_E2E_AUDIO:-file}" \
TEST_RUNNER_BW_E2E_AUDIO_FILE="$PWD/AppTests/mixed.wav" \
TEST_RUNNER_BW_E2E_LONG_AUDIO_FILE="$PWD/AppTests/long.wav" \
TEST_RUNNER_BW_E2E_ENGLISH_AUDIO_FILE="$PWD/AppTests/english.wav" \
TEST_RUNNER_BW_E2E_SPANISH_AUDIO_FILE="$PWD/AppTests/spanish.wav" \
"${BUILD[@]}" test-without-building -skip-testing:BetterWisperE2E/DeviceE2ETests "$@" > "$OUT/xcodebuild.log" 2>&1
STATUS=$?

# Evidence: the event log the app and the keyboard both write.
GROUP=$(xcrun simctl get_app_container "$UDID" "$BUNDLE" groups 2>/dev/null | awk '{print $2}' | head -1)
[ -n "$GROUP" ] && cp "$GROUP/Dictation/events.log" "$GROUP/Dictation/typing-probe.log" "$OUT/" 2>/dev/null

grep -E "Test Case .*(passed|failed)|error:|XCTAssert|\*\* TEST" "$OUT/xcodebuild.log"

# A crash of the app or the keyboard fails the run, even when every test happened to get past it.
sleep 5
CRASHES=$(find "$HOME/Library/Logs/DiagnosticReports" -maxdepth 1 -name "BetterWisper*.ips" -newer "$OUT/started" 2>/dev/null)
if [ -n "$CRASHES" ]; then
  echo "** CRASHED DURING THE RUN **"
  echo "$CRASHES"
  cp $CRASHES "$OUT/" 2>/dev/null
  [ $STATUS -eq 0 ] && STATUS=1
fi
echo "Evidence in $OUT"
exit $STATUS
