# Everything the system keyboard does, and whether ours does it

Measured 15 December 2026, iPhone Duo simulator (iOS 27.2), closed and upright unless noted, BetterWisper 1.0 (10) against the system English (US) keyboard. Nothing in the product was changed.

The goal, in Peter's words: "I should not see or feel any difference when using our keyboard compared to the original keyboard", apart from the bar on top and the position of the globe key.

How to read the tables:

- **Can we?** "Yes" means a public API exists. "Own" means we have to build it ourselves. "No" means iOS does not let a third-party keyboard do it.
- **Size**: S is hours, M is a day or two, L is longer.
- Every line was observed on both keyboards unless it says "not checked". Where "Can we?" was not tried in the probe keyboard, it rests on Apple's API and not on a test here.
- Raw results: [data/gestures.txt](data/gestures.txt), what a keyboard extension can read: [data/extension-probe.log](data/extension-probe.log).

Update: steps 1 and 2 below are done; the tables describe 1.0 (10). Details in sections 6 and 7 of [RESULTS.md](RESULTS.md).

## Recommended order

Biggest effect on accuracy and feel first. Each step is one or more small pull requests with its own E2E tests.

| Step | What | Why here | Size |
|---|---|---|---|
| 1 | Borders between rows and the space bar; right key sizes in all four ways of holding the phone | wrong letters and missing spaces, low risk | M |
| 2 | Borders that follow the text | the likeliest cause of wrong letters | M |
| 3 | Small habits: apostrophe returns to letters, return keeps 123, slide from shift and from 123, delete speed, curly quotes, pressed colours and pop-up | each is felt many times a day | M |
| 4 | `.` `/` `.com` `@` `#` keys by field; our keyboard in ASCII fields | web addresses and email | M |
| 5 | Hold a key for accents; hold space to move the cursor | often used, self-contained | M |
| 6 | Autocorrect, contractions, text replacement, suggestions | the largest visible gap, and the one that can annoy when wrong | L |
| 7 | Swipe typing | needs the word model of step 6 | L |
| 8 | One-handed and split layouts | rarely used | M |

## Typing and touch

| Behaviour | System | Ours | What you feel | Can we? | Size | E2E test |
|---|---|---|---|---|---|---|
| Key frames | see [RESULTS.md](RESULTS.md) | **different** except letters closed and upright | keys not where the thumb expects | Yes | M | frame audit in four states |
| Borders between rows | space begins at y 583 to 589 | **different**: 593 | letters instead of a space | Yes | S | tap columns |
| Borders follow the text | up to 7.5 pt sideways, about 12 up or down | **missing** | wrong neighbouring letters | Own | M | same tap after different words |
| Outer edge of the screen | types | **different**: 7 pt each side dead | a tap on the very edge is lost | No: iOS gives us 452 of 466 pt | - | - |
| Key chosen when the finger lifts | yes | same | - | - | - | exists in the bench |
| Short slip into the next key | keeps the key it landed on, up to 18 pt | **different** (changed, see RESULTS.md section 16; this table first said: the same) | - | - | - | exists in the bench |
| First key after a field gets the cursor | about 250 ms | the same (264 ms; it was 382, see RESULTS.md section 17) | - | - | - | E2E test |
| Very fast typing, overlapping fingers | nothing lost | same | - | - | - | exists |
| Swipe typing | yes, also with autocorrect off; one delete removes the word | **missing**: types one letter | swiping does not work | Own, no API | L | swipe paths for a word list |

## Shift, 123 and capitals

| Behaviour | System | Ours | What you feel | Can we? | Size | E2E test |
|---|---|---|---|---|---|---|
| Shift once, twice for caps lock | yes | same | - | - | - | exists in the bench |
| Automatic capitals: sentences, words, all | yes | same | - | - | - | exists in the bench |
| Slide from shift to a letter | types the capital, shift off again | **missing**: types nothing, shift stays on | lost letter | Yes | S | slide, then a letter |
| Slide from 123 to a number | types it and returns to letters | **missing**: types nothing, stays on 123 | lost number | Yes | S | slide, then a letter |
| Space on 123 returns to letters | yes, unless it is the first key there | **different**: always (fixed, see RESULTS.md section 9) | - | - | - | exists in the bench |
| Apostrophe on 123 returns to letters | yes | **different**: stays on 123 (fixed, see RESULTS.md section 9) | "don't" becomes "don'5" | Yes | S | 123, ', t |
| `, . ? " / @` stay on 123 | yes | same | - | - | - | exists in the bench |
| Return on 123 | stays on 123 | **different**: returns to letters (fixed, see RESULTS.md section 9) | layer changes unexpectedly | Yes | S | 123, return, t |
| Two fast spaces make a period | yes | same | - | - | - | exists in the bench |
| Two slow spaces do not | yes | same | - | - | - | exists in the bench |

## Holding a key

| Behaviour | System | Ours | What you feel | Can we? | Size | E2E test |
|---|---|---|---|---|---|---|
| Accent and symbol menus | after 0.5 s, after shift or delete 1.5 s; slide to choose | **missing** (added, see RESULTS.md section 14) | no é, ñ, €, ° | Own | M | hold each key, compare the list |
| Hold `.com` or `.` | list of endings; depends on the region and on the keyboards that are installed | **missing** (added, see RESULTS.md section 13) | - | Own | S | hold and choose |
| Hold space to move the cursor | keys go blank, cursor follows the finger | **missing** (added, see RESULTS.md section 15) | no precise cursor | Yes: `adjustTextPosition` worked in the probe. Up and down by line only approximately, because we see only nearby text | M | hold, slide, type |
| Hold delete: start | first repeat after 0.47 s | **different**: 0.37 s (fixed, see RESULTS.md section 8) | - | Yes | S | time the first repeats |
| Hold delete: words | from 2.5 s, two words about every 0.35 s | **different**: from 2.0 s, one word every 0.1 s (fixed, see RESULTS.md section 8) | after 5 s ours had left 141 of 324 characters, the system 228 | Yes | S | hold 5 s, count |
| Slide left from delete | one character | **different**: two characters | - | Yes | S | slide, compare |
| Hold globe | list of keyboards and one-handed buttons | list not compared on ours | - | Yes: `handleInputModeList` | - | - |

Menus found on the system keyboard ([letters](system-accents.png), [123 layer](system-accents-123.png)). Read from pictures; check each mark against a zoomed picture before building.

- None: q p f j x v b m, 1 to 9, `: ; ( ) @ ,`
- Letters: w ŵ; e ë é è ê ě ẽ ē ė ę; r ř; t ț ť þ; y ÿ ŷ ý; u, i, o and a with their full sets (a has two rows); s ß ş ș ś š; d ď ð; g ğ ġ; h ħ; k ķ; l ľ ļ ł; z ź ž ż; c ç ć č ċ; n ň ņ ń ñ
- Others: 0 °; - – — •; / \; $ ₽ ¥ € ¢ £ ₩; & §; " « » „ “ ”; . …; ? ¿; ! ¡; ' ` ‘ ’

## Correcting and suggesting

| Behaviour | System | Ours | What you feel | Can we? | Size | E2E test |
|---|---|---|---|---|---|---|
| Autocorrect | `teh` gives "the" | same for 27 phrases typed on both (RESULTS.md section 18); no learning over time | - | Own, with `UITextChecker`: it offered "the" first for `teh` | L | word list, and a list that must stay untouched |
| Undo a correction | delete shows a "teh" bubble, a tap restores it; typed again the same way, the word stays | **partly**: typed again it stays, as on the system keyboard; no bubble | no tap to take it back | Partly: we cannot draw at the word in the app; we can offer it in our bar | with autocorrect | correct, delete, restore |
| Blue line under corrected words | yes | **missing** | - | No: the app draws its text | - | - |
| Contractions | `dont im` gives "don’t I’m" | same for those tried (section 18) | - | Own: the checker offered "don't" first; for `im` "I'm" was first or second | with autocorrect | word list |
| Text replacement | `omw` gives "On my way!" | same in the unit tests; not typed on a simulator with a shortcut set | - | Yes: `requestSupplementaryLexicon` returned it | S | omw, space |
| Names from Contacts | not checked | a name in the system's list stays and gets its capital (unit tests) | - | Yes: the same list returned the simulator's contact names | with autocorrect | a contact's name stays |
| Words learned from you | not checked | **missing** | - | Own: the system's learned words are not available to us | M | - |
| Suggestions above the keys | three, a tap inserts the word and a space | **missing** | - | Own: `UITextChecker` completions worked, but were empty on the first try after start | M | tap a suggestion |
| Grey suggestion inside the text | not seen in these runs | missing | - | not tried | - | - |
| Curly quotes | “ ” | **different**: straight (fixed, see RESULTS.md section 10) | - | Yes: the field says whether it wants them | S | quotes before and after a word |
| Two dashes become a long dash | yes, a short one after a digit; three dots become an ellipsis | **missing** (fixed, see RESULTS.md section 10) | - | Yes, the same way | S | to be written |

## Look and feedback

| Behaviour | System | Ours | What you feel | Can we? | Size | E2E test |
|---|---|---|---|---|---|---|
| Bubble above a pressed letter | about 64 x 67 pt | **different**: 59 x 56 pt (fixed, see RESULTS.md section 11) | smaller | Yes; it cannot rise above our own keyboard | S | measure in a picture |
| Which keys have a bubble | characters only | same | - | - | - | - |
| Pressed letter, light | fades to 221,221,221 | **different**: bluish 187,192,202 (fixed, see RESULTS.md section 11) | darker flash | Yes | S | colour in a picture |
| Pressed space, delete | 196,197,200 | close: 189,194,204 (fixed, see RESULTS.md section 11) | slightly blue | Yes | S | colour in a picture |
| Pressed shift | 196,197,200 | **different**: stays white (fixed, see RESULTS.md section 11) | no feedback | Yes | S | colour in a picture |
| Keys in dark mode | 86,86,86 | **different**: 100,100,100 (fixed, see RESULTS.md section 11) | keys a little lighter | Yes | S | colour in a picture |
| Background, light and dark | 226,227,232 and 55,55,55 | same within 1 | - | - | - | - |
| Delete icon fills when pressed | yes | not compared (fixed, see RESULTS.md section 11) | - | Yes | S | - |
| Quotes on the 123 keys | drawn curly | **different**: straight (fixed) | - | Yes | S | picture |

See [pressed keys](pressed.png) in 1.0 (10): system above, ours below. [Now](pressed-now.png): the system first, then ours, for a letter in light and dark and for space.

## Fields and return key

| Behaviour | System | Ours | What you feel | Can we? | Size | E2E test |
|---|---|---|---|---|---|---|
| Web address | `.` `/` `.com` | **missing** (added, see RESULTS.md section 13) | slow addresses | Yes | M with the next three | each field type |
| Email | `@` `.` | **missing** (added, see RESULTS.md section 13) | slow email | Yes | | |
| Twitter | `@` `#` | **missing** (added, see RESULTS.md section 13) | - | Yes | | |
| Web search | `.` | **missing** (added, see RESULTS.md section 13) | - | Yes | | |
| Numbers and punctuation starts on 123 | yes | not compared in detail | - | Yes | | |
| ASCII fields | system keyboard | **iOS shows its own instead of ours** | the keyboard changes by itself | Probably, by declaring ours ASCII capable; not tried, and it must still offer Chinese | S | open the field |
| Number, phone and decimal pads | system pads | iOS shows its own | none, they look as usual | Leave as is | - | - |
| Password fields | system keyboard | iOS shows its own | none | No | - | - |
| Return key names and colours | blue arrow, magnifier, check and so on | mostly the same; **different** for "next" (ours a blue arrow to a line, system a white ">") and "emergency" (ours plain) | - | Yes | S | picture of each |
| Return greyed out in an empty field | yes | yes, in a lighter grey | - | Yes | S | colour |

See [fields](fields.png): system above, ours below.

## Layouts

| Behaviour | System | Ours | What you feel | Can we? | Size | E2E test |
|---|---|---|---|---|---|---|
| Sideways and open phone | own sizes for each | **different**, see RESULTS.md | up to 16 pt off | Yes | M | frame audit |
| One-handed, left or right | yes, closed phone | **missing** | - | Own | M | frames |
| Split | yes, open and sideways, from a "..." button ([picture](system-split.png)); G and V appear on both halves | **missing** | - | Own | M | frames |
| Emoji key in the bottom row | yes | **missing** | one more step to emoji | Own panel only; we can switch to the next keyboard but not name the emoji one | L | - |
| Dictation key | in the bottom row | our record button in the bar | on purpose | - | - | - |
| Globe | in the bottom row | in the bar | accepted by Peter | - | - | - |

## Settings

| Setting | Can our keyboard know it? |
|---|---|
| Autocorrect, spelling, curly quotes and dashes for this field | Yes, from the field; the values changed with the field in the probe |
| Caps lock switch | Read in the simulator after it had been set. It is an undocumented place, may be closed on a phone, and App Review may object |
| "." shortcut, character preview, prediction, swipe, key sound, key vibration | Came back empty, which can mean "never changed" or "not allowed". Not settled. Safer: our own switches with the system's defaults |

## What was not checked, or cannot be seen in a simulator

- Key sound and vibration. Ours asks iOS for the standard click (`playInputClick`) and adds no vibration to ordinary keys. Whether it sounds and feels the same needs a phone.
- How a real thumb lands, and how either keyboard performs on a real phone. No phone was connected.
- What the system keyboard has learned from Peter on his own phone.
- VoiceOver was not switched on. From the labels alone: the same keys have names on both, ours capitalised ("Shift" and "shift"). Full Keyboard Access was not tried.
- Shake and three-finger undo were not tried.
- The movement when the keyboard appears or changes height was not timed.
- Gestures, colours and field types with the phone sideways or open. Only the drawn keys and the layouts were checked there.
