#!/bin/bash
# Runs the end-to-end journey on a real iPhone connected to this Mac.
#   scripts/e2e-device.sh [device UDID or name]
# The iPhone needs Developer Mode, Settings > Developer > Enable UI Automation, Wi-Fi, and Auto-Lock set to Never.
# Put it next to the Mac's speakers with the volume up: the Mac says the test sentence every 9 seconds
# and the iPhone hears it through its real microphone.
# BW_E2E_PRODUCTS=<folder> runs products that were built and signed on another Mac (the folder holds the
# .xctestrun file and Debug-iphoneos/), so this Mac needs no signing identity or Apple account.
# BW_E2E_ONLY=InKeyboardE2ETests TEST_RUNNER_BW_LAB_MODES=record,sf:zh-CN runs the keyboard-records-by-itself experiment instead.
# BW_E2E_KEEP=1 keeps the installed app and its setup instead of starting from a fresh install.
set -uo pipefail
cd "$(dirname "$0")/.."
DEVICE="${1:-${BW_E2E_DEVICE:-}}"
[ $# -gt 0 ] && shift   # what follows the device goes to xcodebuild
[ -n "$DEVICE" ] || { echo "usage: scripts/e2e-device.sh <device UDID or name>   (see: xcrun devicectl list devices)"; exit 2; }
BUNDLE=com.peterliu.wisper
GROUP=group.com.peterliu.wisper
OUT="${BW_E2E_OUT:-$PWD/build/e2e-device}"
rm -rf "$OUT"; mkdir -p "$OUT"

if [ -n "${BW_E2E_PRODUCTS:-}" ]; then
  PRODUCTS="$(cd "$BW_E2E_PRODUCTS" && pwd)"
  XCTESTRUN=$(ls "$PRODUCTS"/*.xctestrun | head -1)
  [ -n "$XCTESTRUN" ] || { echo "No .xctestrun file in $PRODUCTS"; exit 2; }
  TEST=(xcodebuild test-without-building -xctestrun "$XCTESTRUN" -destination "platform=iOS,id=$DEVICE")
else
  # Signing: either the Apple account in Xcode, or an App Store Connect API key, which works
  # with nobody at the Mac:
  #   BW_ASC_KEY_PATH=/path/AuthKey_XXXX.p8 BW_ASC_KEY_ID=XXXX BW_ASC_ISSUER_ID=... scripts/e2e-device.sh <device>
  AUTH=()
  if [ -n "${BW_ASC_KEY_PATH:-}" ]; then
    AUTH=(-authenticationKeyPath "$BW_ASC_KEY_PATH" -authenticationKeyID "${BW_ASC_KEY_ID:?}" -authenticationKeyIssuerID "${BW_ASC_ISSUER_ID:?}")
  elif ioreg -n Root -d1 -a | grep -A1 IOConsoleLocked | grep -q "<true/>"; then
    # With the screen locked, Xcode's account credentials cannot be read from the keychain,
    # and a signing xcodebuild then drops the account from Xcode altogether. Do not even try.
    echo "The Mac's screen is locked. Unlock it, or pass an API key (see above)."; exit 3
  fi
  xcodegen generate >/dev/null
  BUILD=(xcodebuild -project BetterWisper.xcodeproj -scheme BetterWisperE2E
    -destination "platform=iOS,id=$DEVICE" -derivedDataPath build/dd-device -allowProvisioningUpdates ${AUTH[@]+"${AUTH[@]}"})
  "${BUILD[@]}" build-for-testing > "$OUT/build.log" 2>&1 || { grep -E "error:|BUILD" "$OUT/build.log"; exit 1; }
  PRODUCTS="$PWD/build/dd-device/Build/Products"
  TEST=("${BUILD[@]}" test-without-building)
fi

if [ -z "${BW_E2E_KEEP:-}" ]; then
  xcrun devicectl device uninstall app --device "$DEVICE" "$BUNDLE" > "$OUT/uninstall.log" 2>&1
fi
xcrun devicectl device install app --device "$DEVICE" "$PRODUCTS/Debug-iphoneos/BetterWisper.app" > "$OUT/install.log" 2>&1 \
  || { cat "$OUT/install.log"; exit 1; }

# 4.2 s of speech, then quiet, on a fixed 9 s cycle.
( while true; do
    say -v Tingting "我今天有一个 meeting，要 review 一下这个 feature。" &
    sleep 9
  done ) &
SPEAKER=$!
trap 'kill $SPEAKER 2>/dev/null; killall say 2>/dev/null' EXIT

TEST_RUNNER_BW_E2E_AUDIO=mic \
"${TEST[@]}" -only-testing:"BetterWisperE2E/${BW_E2E_ONLY:-DeviceE2ETests}" "$@" > "$OUT/xcodebuild.log" 2>&1
STATUS=$?

# Evidence: the event log the app and the keyboard both write on the phone.
xcrun devicectl device copy from --device "$DEVICE" --domain-type appGroupDataContainer --domain-identifier "$GROUP" \
  --source Dictation/events.log --destination "$OUT/events.log" > "$OUT/copy.log" 2>&1 || echo "Could not copy events.log (see $OUT/copy.log)"

grep -E "E2E-NOTE|Test Case .*(passed|failed)|error:|\*\* TEST" "$OUT/xcodebuild.log"
echo "Evidence in $OUT"
exit $STATUS
