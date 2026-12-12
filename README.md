# BetterWisper

An on-device dictation keyboard for iPhone, built for speech that mixes Chinese and English in one sentence.

## What it does

- **Keyboard:** one row with a switch-keyboard button, the state of the dictation and a record button.
- **Transcription:** Whisper large-v3 turbo through [WhisperKit](https://github.com/argmaxinc/argmax-oss-swift), fully on the phone. There is no language to choose: each dictation is transcribed in the language it was spoken in. In Chinese, English words stay English and the characters come out Simplified (the rules are in `LanguageRules`).
- **Cleanup:** hesitation sounds such as 嗯, 呃, um and uh are removed. Your wording is not changed.

## How it works

iOS does not let a keyboard extension use the microphone. The app owns the recording session and keeps it on after the last dictation for as long as the user chose: 15 minutes, 1 hour (the default), or until turned off. The first tap on record opens the app; after you swipe back, the keyboard starts and stops recording from any app.

| Folder | Contents |
|---|---|
| `App/` | Onboarding, home screen, audio capture, transcription, dictation engine |
| `Keyboard/` | The keyboard extension |
| `Packages/WisperCore/` | The protocol between app and keyboard, shared storage, filler-word cleanup |
| `AppTests/` | Tests that run the real model on recorded sentences: mixed Chinese and English, English, Spanish, a long dictation |

## Build

Requires Xcode 27 and [XcodeGen](https://github.com/yonaskolb/XcodeGen).

```sh
xcodegen generate
swift test --package-path Packages/WisperCore
xcodebuild test -scheme BetterWisper -destination 'platform=iOS Simulator,name=iPhone 18 Pro'
```

`BetterWisper.xcodeproj`, the `Info.plist` files and the entitlements files are generated from `project.yml`. Edit `project.yml`, then regenerate.

## End-to-end tests

`E2ETests/` drives the real UI the way a new user would: onboarding, the microphone alert, the model download, adding the keyboard and Full Access in Settings, then dictating into Reminders and Safari through the keyboard strip.

```sh
scripts/e2e.sh                                   # all tests, fresh install, on the iPhone Duo simulator
BW_E2E_DEVICE="iPhone 18 Pro" scripts/e2e.sh     # another simulator
BW_E2E_AUDIO=mic scripts/e2e.sh                  # the Mac speaks into the simulator's microphone
BW_E2E_KEEP=1 scripts/e2e.sh -only-testing:BetterWisperE2E/DictationE2ETests/testWaveformReactsToSound
scripts/e2e-device.sh <device UDID>              # the journey on a real iPhone, by real microphone
```

By default the app hears a recording of one sentence (`AppTests/mixed.wav`) in place of the microphone samples, through a hook that exists only in Debug builds; the audio engine and everything after it run as usual. Evidence lands in `build/e2e/`: the test log, the tests' notes, UI hierarchy dumps and `events.log`, the log the app and the keyboard both write.

The simulator never suspends a background app and has no memory or background-GPU limits, so these tests cannot stand in for a real iPhone. `scripts/e2e-device.sh` runs the same journey on one; it needs Developer Mode, Enable UI Automation, and an Apple account in Xcode to sign the test runner. On a real iPhone the script cannot yet turn on Allow Full Access by itself: it taps the switch and the alert, Settings then shows the switch on, and the keyboard is still told it has no Full Access. Until that is understood, add the keyboard and turn Full Access on by hand, then run it with `BW_E2E_KEEP=1`. It has not yet completed a dictation on a real iPhone.

## Status

Verified in the simulator: build, core tests, the transcription test, onboarding, and the keyboard strip opening the app. Not yet verified: a full record, transcribe and insert round trip, which needs a real iPhone.

### Rules for changes

- Every new feature or fix comes with end-to-end tests that cover it, written first and seen failing.
- The full suite (`scripts/e2e.sh`, from a fresh install) passes before anything is merged to `main` and before every TestFlight upload. Reports name the commit and the run that back them.
- One pull request per bug fix or feature. A release build may bundle several.
