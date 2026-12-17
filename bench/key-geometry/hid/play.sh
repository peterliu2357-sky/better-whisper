#!/bin/bash
# play.sh <name> <keyboard id> [VAR=value ...]  Plays build/out/<name>-touches.json on the bench's field, without XCTest.
# The keyboard has to be in the simulator's list, and ours has to have its keys open. The log is build/out/<name>.log.
set -uo pipefail
cd "$(dirname "$0")/.."; D="$BENCH_DEVICE"; O="$PWD/build/out"; N=$1; K=$2; shift 2
[ build/hid -nt hid/hid.m ] || xcrun clang -fobjc-arc -Wno-everything -isysroot "$(xcrun --sdk iphonesimulator --show-sdk-path)" -target arm64-apple-ios27.0-simulator hid/hid.m -framework Foundation -framework CoreGraphics -o build/hid || exit 1
for v in "$@"; do export "SIMCTL_CHILD_$v"; done
: > "$O/$N.log"
SIMCTL_CHILD_BENCH_LOG="$O/$N.log" SIMCTL_CHILD_BENCH_KEYBOARD=$K xcrun simctl launch --terminate-running-process "$D" com.peterliu.keybench >/dev/null
sleep 3.5; xcrun simctl io "$D" screenshot "$O/$N-before.png" 2>&1 | grep -i error
xcrun simctl spawn "$D" "$PWD/build/hid" "$O/$N-touches.json" "$O/$N-played.json" "${PAUSE:-0.5}"
xcrun simctl io "$D" screenshot "$O/$N-after.png" >/dev/null 2>&1
