#!/bin/bash
# run.sh <test> <name> <keyboard id> <landscape 0|1> [VAR=value ...]   e.g. run.sh testFrames outer-portrait-system en_US 0
# The folded state of the iPhone Duo is set beforehand. Results go to $BENCH_OUT (default build/out beside this script).
set -uo pipefail
cd "$(dirname "$0")"
D="${BENCH_DEVICE:-1411CBBA-E901-4770-ABD4-622CB1D6C73F}"
export TEST_RUNNER_BENCH_OUT="${BENCH_OUT:-$PWD/build/out}"; mkdir -p "$TEST_RUNNER_BENCH_OUT"
T=$1; export TEST_RUNNER_BENCH_NAME=$2 TEST_RUNNER_BENCH_KEYBOARD=$3 TEST_RUNNER_BENCH_LANDSCAPE=$4; shift 4
for v in "$@"; do export "TEST_RUNNER_$v"; done
X=(xcodebuild -project KeyBench.xcodeproj -scheme KeyBench -destination "platform=iOS Simulator,id=$D" -derivedDataPath build/dd)
if [ "$T" = build ]; then xcodegen generate >/dev/null; "${X[@]}" build-for-testing 2>&1 | grep -E "error:|TEST BUILD"; exit; fi
"${X[@]}" test-without-building -only-testing:KeyBenchTests/${BENCH_CLASS:-KeyBench}/$T > "$TEST_RUNNER_BENCH_OUT/$TEST_RUNNER_BENCH_NAME-xcodebuild.txt" 2>&1
grep -E "Test Case.*(passed|failed)|error:" "$TEST_RUNNER_BENCH_OUT/$TEST_RUNNER_BENCH_NAME-xcodebuild.txt"
