# Back in the first app, the keyboard is missing

16 December 2026, iPhone Duo simulator, iOS 27.2, closed and upright. The trip: a new reminder in Reminders, the address field in Safari, back to Reminders, which was never closed.

## What was found

**It is the simulator (or iOS in it), not BetterWisper.** The same trip with three keyboards, each the only one in the list (`bench/key-geometry/Tests/ReturnTests.swift`):

| Keyboard | Missing after coming back | Still missing after a tap on the field |
|---|---|---|
| Apple's English (US) | 0 of 6 | 0 of 6 |
| BetterWisper | 10 of 10 | 10 of 10 |
| A bare keyboard that only draws the word "probe" | 10 of 10 | 10 of 10 |

Reminders has its cursor in the field and leaves room for a keyboard, but none is drawn. Staying in Safari for 20 seconds instead of 2 made no difference. Putting the cursor in the notes field of the same reminder brought the keyboard up in 8 of 8 trips. Leaving for the Home Screen and coming back did not help (4 of 4 end-to-end runs). An earlier version of this page said it did; in the trips the keyboard was already back by then.

**It did not become more frequent.** In the saved full runs the test met it in all ten from 6 December to the morning of 7 December, and in some but not all since. No commit stands out, so there was nothing to bisect.

**No crash.** This Mac has no crash or memory report of the keyboard.

## What is not known

- Why the keyboard does come back in some end-to-end runs (about one in three lately). These differ from the trips above: they dictate, and other keyboards are in the list.
- Whether a real iPhone does it. It did not when tried by hand on 6 December. The iPhone 13 Pro Max was not connected for this investigation.

## The test

`testReturningToTheFirstAppStillInsertsText` used to accept any failure after coming back, so it would not have noticed a fault of ours either. It now accepts none. When the keyboard is missing it puts the cursor in the notes and back in the title, requires BetterWisper to be on screen, and requires the dictated sentence to arrive exactly once. It writes to the notes of the run whether the keyboard came back by itself.

It goes to the notes before it touches the title. The first version tapped the title first, and in one full run the edit menu this brings up lay over the notes: the tap hit Paste.

It would not notice if BetterWisper alone stopped coming back by itself, because the simulator hides that. Only a real iPhone can show it.

Changing the list of keyboards while the simulator runs can leave it showing the English keyboard after an app switch. Restart the simulator after `ReturnTests`.
