# Are our keys the same size and in the same place as the system keyboard's?

Measured 15 December 2026 on the iPhone Duo simulator (iOS 27.2), BetterWisper 1.0 (10) against the system English (US) keyboard. The tools are in `bench/key-geometry`. Sections 1 to 4 describe 1.0 (10), before anything was changed; section 6 says what has been done since.

**Short answer: no, not 100%.**

1. Phone closed and upright, the letters are drawn within about 0.5 pt of the system's. In the other three ways of holding the phone, and for `. , ? ! '` in all four, keys are off by up to 16 pt.
2. What a tap types differs even where the drawing matches. The system keyboard moves the borders between keys depending on what was just typed. Ours never move. This is the most likely reason for typing wrong letters on ours and not on the system's.
3. Our space bar begins to take touches about 10 pt lower than the system's, so a thumb that lands a little high types a letter instead of a space. The border between the second and third row is about 4 pt low.

## 1. Where the keys are drawn

Read from screenshots. Distance of our key's centre from the system's, worst key in each group, and the difference in size. Every key on every layer is in [frames.md](frames.md).

| How the phone is held | Letters: centre | Letters: size | `. , ? ! '`: centre | Row distance, system / ours |
|---|---|---|---|---|
| Closed, upright | 0.5 pt | same | 3.5 pt | 56 / 56 |
| Closed, sideways | 15.8 pt across, 2.3 pt up or down | inner keys 3 pt wider, Q and P 11 pt narrower, 2 pt lower | 15.7 pt | 42.3 / 40 |
| Open, upright | 7.5 pt across, 7.3 pt up or down | 2 pt wider | 9.8 pt | 59.8 / 56 |
| Open, sideways | 0.3 pt | 1 pt narrower | 6.7 pt | 51.7 / 51.8 |

- The earlier test `testKeysSitWhereTheSystemKeyboardsDo` covers only closed and upright, only ten keys, and none of the 123 layer. That is why the rest went unnoticed.
- The keys for open and upright were never measured before; ours are the closed phone's, stretched.
- Closed and sideways we use the open phone's proportions, which do not fit.
- The bottom row differs on purpose: the system has 123, globe, emoji, space, dictation, return. Ours has 123, space, return, so our space bar is about 137 pt wider on the closed phone and its middle is 23 pt further left.
- Height of the system keyboard without its prediction bar: 245 pt closed upright, 185 closed sideways, 253 open upright, 219 open sideways. Our keys are 224, 164, 224 and 207 pt plus the 64 pt bar.

## 2. What a tap types

Closed, upright. About 3,000 taps one point apart along every row and nine columns, and 2,262 taps six points apart over all letters, on each keyboard. Each tap went into an empty field with autocorrect, prediction and capitals off.

![Hit areas: the system keyboard above, ours below](hit-areas.png)

Top: system. Bottom: ours. One colour per key; the outlines are the drawn keys.

**Between keys in a row**, where the typed letter changes (x, in points):

| | q/w | w/e | e/r | r/t | t/y | y/u | u/i | i/o | o/p |
|---|---|---|---|---|---|---|---|---|---|
| Middle of the gap | 49 | 95 | 141 | 187 | 233 | 279 | 325 | 371 | 417 |
| Ours | 49 | 96 | 141 | 187 | 233 | 279 | 325 | 370 | 417 |
| System, empty field | 46 | 87-92 | 148 | 194 | 225 | 271 | 324 | 362 | 424 |

Even in an empty field the system makes some keys larger: e and o gain 10 to 16 pt, t loses 15.

**Between rows**, how far from the middle of the gap the typed key changes. Positive is lower on the screen. Median of five columns of taps in each state, one point apart (`bench/key-geometry/borders.py`):

| | Row 1 / 2 | Row 2 / 3 | Row 3 / space |
|---|---|---|---|
| Ours, all states | +4.5 | +4.5 | +4.5 |
| System, closed upright | +7.5 | +0.5 | -5.5 |
| System, closed sideways | +4.2 | +0.8 | -6.2 |
| System, open upright | +6.3 | +0.3 | -9.4 |
| System, open sideways | +1.6 | -0.4 | -9.1 |

A single column can differ from its median by up to 10 pt, because even in an empty field the system favours some letters: the space bar begins right at the gap under C and B, and 6 to 9 pt higher under X, V and N.

Correction: the first version of this page said that every border between rows was too low, from fewer and less even measurements. The one between the first two rows was about right.

We took our borders from the frames the system reports to assistive technology. Those are not the borders it types by.

**At the edges.** The system types from the very edge of the screen and from at least 6 pt above the first row. On the closed phone iOS gives our keyboard 452 of the 466 pt: 7 pt on each side typed nothing on ours. An extension cannot change that.

## 3. The borders move with the text

Two or more letters were typed, then one tap near a border. Letters on the left of the line won up to the given distance from the middle between the two keys. Steps of 3 pt, so each value is good to 1.5 pt.

| Border | After | Border moved | After | Border moved |
|---|---|---|---|---|
| e / r | `th` | +4.5 to +7.5 (e larger) | `fo` | -7.5 (r larger) |
| w / e | `th` | -7.5 (e larger) | `ho` | +7.5 (w larger) |
| u / i | `q` | +7.5 (u larger) | `th` | -7.5 (i larger) |
| y / u | `q` | -7.5 (u larger) | `the` | +7.5 (y larger) |
| o / p | `t` | +7.5 (o larger) | `hel` | -7.5 (p larger) |
| a / s | `th` | +7.5 (a larger) | `i` | -7.5 (s larger) |
| n / m | `a` | +7.5 (n larger) | `fro` | -4.5 to -7.5 (m larger) |
| e / d (up and down) | `th` | +13.5 (e larger) | `an` | -7.5 to -10.5 (d larger) |

- The same tap can therefore type either letter within a band of about 15 pt sideways and 21 to 24 pt up and down. A key is 40 pt wide.
- It is not autocorrect: the result is the same with autocorrect switched off, and the letter is already right when it appears.
- There is a limit. Sideways no border moved more than 7.5 pt, so a tap within about 15 pt of a key's centre always typed that key.
- g / h after `n` moved by different amounts in the two runs, and g / b gave no usable result, because h wins at the point where the three keys meet.

## 4. How each keyboard decides

| | System | Ours |
|---|---|---|
| Which row | depends on place and text | the nearest row (`KeysView.key(at:)`) |
| Which key | depends on place and text | the cell the finger is in, fixed |
| Down or up | **corrected, see section 16**: the key the finger landed on, until it is 18 pt away | the key under the finger when it lifts |
| Finger slips 4 to 18 pt into the next key | it depends on where it landed, see section 16 | types the next key |
| Place used | not visible from outside | the plain touch location; no correction, no prediction |

Correction: this section first said that both type the key the finger lifts from, and that slips do not explain wrong letters. Both were wrong. The slips played then began in the middle of a key, 23 pt from its border, so that all of them were 27 pt long or more. Shorter ones had not been tried.

## 5. What to do

| | Change | Gain | Risk | Size | How to test |
|---|---|---|---|---|---|
| a | Border of the third row 4 pt higher, of the space bar 10 pt higher | fewer letters typed instead of a space | very low | S | tap columns, compare with the table above |
| b | Right sizes for the three other ways of holding the phone, and for `. , ? ! '` | keys where the thumb expects them | low | S to M | this audit as an E2E test in all four |
| c | Borders that follow the text: letter statistics for English, built into the keyboard, at most 7.5 pt sideways and about 12 pt up or down | the largest one for wrong letters | medium: names, codes and Chinese pinyin could suffer; the limit and an off state where the field is for codes keep it safe | M | the prefix test of section 3, plus a test that a tap within 15 pt of a centre always types that key |
| d | A fixed shift per key for how thumbs land | unknown | low | S | only from real typing on a phone |
| e | Autocorrect | large, but a different thing: it repairs words afterwards | medium | L | see PARITY.md |

Order: a and b together, then c, then e. Leave d until there is data from a phone. c needs only a small table and the text our keyboard already remembers, so it costs no request to the app for each key.

## What this does not show

- It is the simulator. Taps are exact points; a thumb is a blurred patch and iOS may treat it differently on a phone. The 13 Pro Max was not connected, so nothing was checked on a real device.
- The system keyboard learns from its user. Peter's phone will have different borders from a simulator that has hardly been used. These runs also taught the simulator a few nonsense words.
- Hit areas and moving borders were measured closed and upright only; in the other three states only the drawn keys were.
- How the system decides is inferred from what it typed.
- One correction to the fast typing tests of 1.0 (10): the tool that plays the touches leaves out pauses, so the runs labelled 8 to 20 keys a second were really about 12 to 30. The result, nothing lost, stands.

## 6. Since then

Rows a and b of section 5 are done, on the branch `fix/key-geometry`:

- The keys have their own measured sizes in each of the four states, on all three layers, corners included (they are rounder on the open phone: 12 pt, not 10). Every edge of every key that both keyboards have is within 0.8 pt of the system's. The only exception is the outer edge of the outermost keys on the closed phone, up to 1.1 pt, because iOS gives a keyboard nothing beyond 7 pt from the screen's edge.
- Rows begin +4.5, +0.5 and -6 pt from the middle of the gap above them.
- `KeyGeometryE2ETests` compares both keyboards on the screen, pixel by pixel, and taps on both sides of each border. Both tests failed before the change. A test cannot fold or turn the phone, so a full run covers one state and `scripts/e2e.sh` says how to run the others.
- Other iPhones held sideways keep their old sizes: they have not been measured.

## 7. Borders that follow the text

Row c of section 5, on the branch `feature/adaptive-targets`.

**How it decides.** Near a border, the letter that is likelier after what was typed reaches into its neighbour: 2.5 pt sideways and 4 pt up or down for each factor of e between the two, at most 7.5 and 12. Four things never change: a tap within 15 pt of the middle of a letter types that letter; no letter reaches into the space bar as it is drawn; in an empty field, after a digit or after an apostrophe nothing moves; nor does anything on the 123 and #+= layers, in fields for web addresses, email and numbers, or where the app switched corrections off.

**Where the odds come from.** `EnglishWords.swift`, about 1,300 everyday words in rough order of use. The list was written for this project from general knowledge, not copied from any word list or corpus, so no other licence applies. Its order is an estimate and not a count. It is built into the keyboard. The text comes from what the keyboard already remembers: no request to the app for a key, nothing stored, nothing sent.

**Compared with the system keyboard.** All borders of section 3 move the same way and by the same amount, within one measuring step of 3 pt. The start of a word was measured as well, after "a " and after "is " with the same result (`bench/key-geometry/starts.py`), from the middle between the keys:

| | q/w | t/y | u/i | h/j | k/l | x/c | c/v | v/b | r/t | o/p | z/x |
|---|---|---|---|---|---|---|---|---|---|---|---|
| System | -7.5 | +7.5 | -4.5 | +4.5 | -4.5 to -7.5 | -7.5 | +7.5 | -4.5 | -1.5 | -4.5 | +4.5 |
| Ours | -7.5 | +5.1 | -4.7 | +4.5 | -3.5 | -7.5 | +4.9 | -5.6 | -5.8 | +2.1 | +0.6 |

The last three are where ours differs most, up to 7 pt. Other pairs are within 4.5 pt.

**Speed.** In the keyboard itself, over the fast typing tests, a finger going down takes 0.18 ms at the median before and after this change, 0.31 and 0.35 ms at the 95th percentile. Reading the words takes about 6 ms once, after the keys have come up.

**Not known.** Whether Peter makes fewer mistakes: only typing on the phone can tell. The system keyboard also learns from its user, and ours does not. Pinyin typed on these keys gets the odds of English words, within the same limits. The taps were tested closed and upright only.

## 8. Holding delete

Measured with `bench/key-geometry/deletes.py`, closed and upright, on the branch `fix/delete-repeat`.

| | System | Ours before | Ours now |
|---|---|---|---|
| First character after the finger goes down | 0.15 s | 0.05 s | 0.05 s |
| First repeat | 0.64 s | 0.45 s | 0.64 s |
| Single characters | 21, one each 0.1 s | 19 | 21, one each 0.1 s |
| Then | two words each 0.35 s, from 2.7 s | one word each 0.1 s, from 2.0 s | two words each 0.35 s, from 2.7 s |

**What counts as a word.** The word with the punctuation and spaces after it; "don't", "3.5" and "1,000" are one, "4:30", "e.g." and "well-known" are two. Punctuation after a space goes alone, and so does each emoji. Chinese goes word by word, cut by the word list built into iOS. In a field that tidies up (`smartInsertDeleteType`, on unless the app turns it off) one space before the word goes too. Eleven recorded texts are unit tests, and the end-to-end test holds delete on both keyboards and compares every step.

**Left different on purpose.** The first character still goes a tenth of a second sooner than on the system keyboard. At the start of a sentence iOS tells other keyboards nothing about what comes before, so there one space stays until the next step.

**Not known.** How it goes with text after the cursor; where the field tidies up there, the system may leave a space that ours takes.

## 9. When the letters come back

Measured with `bench/key-geometry/layers.py`: every key of the 123 and #+= pages, then a T to see which page is up. Branch `fix/layer-return`.

- An apostrophe brings the letters back, from both pages. No other character does.
- Space brings them back, unless nothing else was typed since the letters were left. A space as the first key on 123 stays there, and so does a second one. Return, delete and coming back from #+= count as something else.
- Return and delete never do.
- A field that begins on the numbers keeps them, whatever is typed.

Before, ours went back after every space and every return, and not after an apostrophe. Now the end-to-end test types the same 14 sequences on both keyboards and compares the text.

**Not measured.** The apostrophes in the menu of a held key, and how the phone's other ways of being held behave (nothing suggests that they differ).

## 10. Quotes, dashes and dots

Measured with `bench/key-geometry/punct.py` in some 150 cases. Branch `feature/smart-punctuation`.

- A quote opens at the start, after a space or a new line, and after ( [ { < / = @ and any dash. Otherwise it closes. After an opening quote the other kind opens and the same kind closes. The apostrophe follows the same rule, so '90 gets the opening one.
- A second hyphen makes a long dash, or a short one after a digit; a hyphen after a short dash makes it long. It does not matter how long ago the first hyphen was typed.
- A third dot makes an ellipsis.
- None of it in fields for web addresses, email and ASCII, unless the app asks for it, or where the app turned it off. The setting for dashes is the one for the ellipsis too.
- A sentence may begin with a quote or end with one: the next letter gets its capital all the same.
- The two quote keys are drawn curly in every field.

The end-to-end test types the same lines on both keyboards in five fields and compares the text.

**Not known.** Text after the cursor was not tried. Where iOS tells other keyboards nothing of the text before the cursor, a quote opens.

## 11. Pressed keys

Read from pictures taken while a key is held, on both keyboards, in all four ways of holding the iPhone Duo, light and dark. Branch `fix/pressed-look`.

| | System | Ours now |
|---|---|---|
| Letter key, light / dark | 229 / 120 | 229 / 119 |
| Space, delete, return, and shift as it goes on, light / dark | 197,197,201 / 143 | 197,197,201 / 144 |
| Shift as it goes off, 123, #+= | no change | no change |
| Keys in the dark, not pressed | 87 | 87 |
| Pop-up | 24 pt wider than its key | the same |
| Its height: closed upright, closed sideways, open upright, open sideways | 68, 61, 68, 70 pt | the same within 1.2 pt |
| Delete while pressed | filled icon | filled icon |

The end-to-end test compares the colours, the edges of the pop-up and the size and height of the letter in it. The icon and the shadow were compared by eye.

**Still different.** iOS keeps other keyboards about 7 pt away from the sides of the closed phone held upright, so the pop-ups of Q and P stand that much further in. Above the first row the keyboard ends 3 pt lower than the system's pop-up does, so ours is that much shorter there.

**Found on the way.** Small letters on the keys sat about 2 pt lower than the system's and looked a little bolder, and . , ? ! ' were drawn smaller: see section 12.

**Not measured.** How fast the pop-up goes after the finger lifts, and pressed keys with a coloured return key.

## 12. What is on the keys

Every letter, small and capital, digit, sign and icon of the four pages, read from pictures of both keyboards in all four ways of holding the iPhone Duo, light and dark: the box around it, and how much is drawn in it. Branch `fix/key-labels`. See [side by side](labels-now.png): the system first, then ours, for the small letters and for the signs.

Before, closed and upright:

| | Off by |
|---|---|
| Small letters | 2.7 pt too low, 1 pt too small, 5% too heavy |
| Capitals and digits | 1 pt too low, 5% too heavy |
| . , | 2.7 and 3.2 pt too high, a fifth too small |
| ? ! ' | a sixth too small |
| / ( ) [ ] { } < > and others | 3 pt too low |
| * and the bullet | a third too small |

Open, and closed sideways, the letters were also 8 to 14% too small.

Now, in all four ways: within 0.9 pt in height on the key, 1.2 pt sideways, 1.1 pt in height, 1.4 pt in width and 15% in weight; the typical difference is a pixel or two.

**Still different.** The system keyboard is set in another cut of Apple's font (SF Compact, judging by its outlines), which apps cannot ask for and may not bring along. M is therefore up to 1.8 pt wider on ours, / and \ a little steeper, and #+= a little taller. O, Q, C and G are drawn in a narrower width of the font apps have, which is within 1 pt.

**Not compared.** The return key with a word or a colour, capitals with caps lock, and iPhones other than the Duo, for which the sizes are derived from it.

## 13. Fields with keys of their own

Measured with `bench/key-geometry/fields.py`; branch `feature/field-keys`. See [side by side](fields-now.png): the system first, then ours, with `.com` held in a web address and the full stop held in an email address.

| Field | Keys on the letter page | On the 123 and #+= pages |
|---|---|---|
| Web address | `.` `/` `.com` instead of space | space, and a wider return |
| Email | space `@` `.` | space |
| Posts | space `@` `#` | space |
| Web search | space `.` | space `.` |

Held for half a second, `.com`, and the full stop of an email address or a search, offer the endings of addresses; the full stop of a web address offers an ellipsis. The endings go by the region and by the keyboards that are installed, not by the languages of the iPhone. In the US with the English keyboard alone: `.us .edu .com .net .org`. With Pinyin as well: `.中国 .sg .cn .us .org .edu .com .net`, and above them `.台湾 .香港 .澳门 .新加坡`.

Two end-to-end tests compare both keyboards: where the keys are (within 0.8 pt), what is on them (within a pixel or two, see section 12), what they type, and what twelve held keys and slides choose. They passed in all four ways of holding the iPhone Duo.

**Different on purpose.** Our bar has the globe and the microphone, so the bottom row has no globe, emoji and dictation keys. The key next to 123 takes the place of the first two, and the full stop of a search that of the third. Everything else is where the system has it, so the same tap types the same. In a field for posts the system has no return key on the letters; ours is where its dictation key is.

**Still different.** iOS keeps other keyboards about 7 pt away from the sides of the closed phone held upright, so the widest menu is that much narrower there.

**Corrected.** This section used to say that on the open phone the system keyboard drops the menu and reads a swiped word when the finger goes three to four keys far. That was the test's own finger, which began to drift while it should have held still. With a still finger both keyboards keep the menu and choose the same, in both ways of holding the open phone; the end-to-end test now has that slide too.

**Not known.** Which endings other regions and languages add: only the US, alone and with Simplified Chinese, was measured. Elsewhere ours offers the ending of the region. With neither Pinyin nor emoji installed the system's 123 key is wider and its three web address keys are a little wider too; ours stay as they are.

## 14. Held keys

Measured with `bench/key-geometry/holds.py`; branch `feature/accents`. See [side by side](menus-now.png): the system first, then ours.

| | What the system keyboard does, and ours now |
|---|---|
| Which keys | 18 of the 26 letters, small and capital, 11 signs and the 0; the list is in `KeyMenu.swift` |
| When | after 0.5 s. A letter right after shift or delete waits 1.5 s, until something is typed; not with caps lock on |
| Where | the key's own letter stands above the key. A menu with at least as many choices on one side as there are keys there goes to that edge of the keyboard, though it might fit as it is: e to the right, i to the left |
| Choosing | the nearest choice sideways, however far up or down the finger is; with two rows also the nearer row |
| Afterwards | a choice from the apostrophe returns to the letters, as the apostrophe does |

Two end-to-end tests touch both keyboards at the same points and compare what is typed: 64 holds and slides on small letters and signs, 11 on capitals and on the waiting time. All were the same in all four ways of holding the iPhone Duo. The menus of 0, % and = were compared in pictures only.

**Still different.** iOS keeps other keyboards about 7 pt away from the sides of the closed phone held upright, so the menus of u, i, o and e are up to that much narrower there. Nothing can be drawn above our own keyboard, so the two rows of the menu of a are closer together than the system's.

**Not known.** Other languages' keyboards order or add choices differently; only US English was compared.

## 15. The space bar as a trackpad

Measured with `bench/key-geometry/pad.py`; branch `feature/trackpad`. See [held](trackpad-now.png): the system first, then ours.

| | What the system keyboard does, and ours now |
|---|---|
| When | the space bar held between 0.35 and 0.4 s (ours 0.375 s), while the finger strays no more than 17 pt. A shorter touch types a space, a longer one none |
| Looks | the keys go blank within 0.15 s: 242,242,247 in the light, 74,74,74 in the dark |
| How far | as far as a slow finger in points, not in letters. Faster goes further: 1.1 times at 107 pt a second, 1.6 at 275, 1.7 at 320, more than 2 at 530 |
| Up and down | by lines of 20 pt, at the same rate; a short line in between does not lose the column |
| Line ends | the cursor stops at them. At the start of the text what the finger does beyond is forgotten, so the way back begins at once |
| Afterwards | the page stays: after a 5 on the 123 page, the next key is still a digit |

An end-to-end test plays twelve holds and slides on both keyboards and looks where the next letter goes. In all four ways of holding the iPhone Duo slow slides end within one character of the system's, fast ones within two.

**How it knows the text.** iOS tells a keyboard only the sentence around the cursor, and nothing beyond a line break. So when the finger wants to leave it, the cursor first goes to the end of what is known, where the app tells the next piece, and then to its place. That takes about 0.04 s for each piece, in which the cursor can be seen at that end.

**Still different.**
- No app tells a keyboard where it breaks a long line. Ours guesses, with text of the usual size across the whole screen, so going up or down inside a long paragraph ends near the system's place: 6 to 8 characters away in the test, further where the text is larger or its field narrower. Sideways ours goes on over such a break; the system stops there.
- A flick of 40 pt in a tenth of a second takes the system's cursor almost twice as far as ours.
- On the system keyboard a second finger selects text. iOS lets no other keyboard select.

**Not known.** Whether the system gives a tap in the hand when it begins, which a simulator cannot show; ours gives a light one. Fields that tell nothing of their text: there ours moves as if all letters were an n.

## 16. The key is the one the finger landed on

Measured with `bench/key-geometry/slips.py` and `slips2.py`, closed and upright; branch `fix/landing-key`. First noticed in a separate audit of the keyboard, and repeated here. The touches come from `bench/key-geometry/hid`, which keeps the time of every touch; XCTest's own player leaves out the pauses between fingers.

A finger lands 2, 8 or 14 pt before the border of two keys and lifts beyond it:

| The finger has moved | System | Ours before | Ours now |
|---|---|---|---|
| 6, 12, 16, 17, 17.5 pt | the key it landed on | the key it lifts from | the key it landed on |
| 18 pt and more | the key it lifts from | the key it lifts from | the key it lifts from |

- The same from side to side and up and down, between g and h, e and r, t and g, both ways, and for touches of 40, 60, 80, 150 and 300 ms.
- Across and down count separately: at 45 degrees 25 pt are not enough and 26 are, which is 18 in each.
- It is the distance from where the finger landed that counts, not how far it is past the border.
- The space bar and the letters slide into each other by the same rule. Ours did not let a finger leave the space bar.

**Why it matters.** A thumb rolls a few points as it lifts. On the system keyboard that changes nothing. On ours it typed the neighbour whenever the thumb had landed near that side of the key.

**Still different.** A finger that goes to another key and comes back over the border within the same touch: ours then goes by the distance from where it changed, the system at times by something else. From 30 pt on the system may read a slide as a swiped word. Sliding from the space bar onto return types nothing there, and a space here.

**Not known.** How far Peter's thumbs roll. A simulator has no thumbs.

**Sentences typed by rolling thumbs.** Letters wrong with corrections off, closed and upright, 8 to 12 pt of roll to the left while lifting (`thumbs.py`, true timing):

| Where the thumb lands | Before | Now | System |
|---|---|---|---|
| spread by 8 pt, rolls 12 | 15 of 462 | 1 | 1 |
| 6 pt left, spread by 8, rolls 8 | 29 of 462 | 0 | 10 |
| 12 pt left, spread by 10, rolls 8 | 85 of 462 | 26 | 14 |
| always 22 pt left, rolls 8 | 95 of 154 | 11 | 3 |

The last two rows are what is left: the system seems to get used to a thumb that always lands to one side.

## 17. The first key after a field gets the cursor

Taps on g every 40 ms, all the time, while a field is left and entered again (`first.py`; milliseconds from the field getting the cursor to the first letter, eleven times each, closed and upright, our keyboard still running):

| | Middle value | Range |
|---|---|---|
| System | 249 | 217 to 292 |
| Ours before | 382 | 350 to 400 |
| Ours now | 264 | 214 to 265 |

**Cause.** The keys come up with an animation of 0.2 s, and an animated view takes no touches unless it is told to. Now it is told to. No letter was lost after the first one in any of them.

**From nothing.** With our process ended before, the first letter comes 936 to 953 ms after the cursor (four times). That includes iOS starting the process; what a bare extension takes in this test was not measured.

## 18. Mistyped words

**What Peter typed on 1.0 (12)**, with the wrong keys he hit: `I thibk there is still sowmthing iff, i juat type as usual and on proginal keyboad iw ont have issue like these. Leta tey to match the original, i think there is still soemthjng thats missing`. Without corrections that is what stays in the text. Apple's keyboard makes it `I think there is still something off`, `I just type as usual and on original keyboard I won't have issue like these`, `Let's try to match the original`, `I think there is still something that's missing`. So part of "on the original keyboard I do not have issues like these" is not where the finger lands but what happens after.

**What we do now.** When a word ends (space, return, punctuation), it is read again as a slip of the fingers: a neighbouring key, two letters in the wrong order, a doubled or a missing letter, a letter where the space bar was meant (`it isbgood`), no space (`inthe`), the space one letter early or late (`thed og`, `iw ont`), a missing apostrophe (`dont`, and by what stands before or after: `its good`, `well see`, `were late`, `id like`), a capital (`monday`, `iphone`, `i`). The user's text replacements and the names in Contacts come from the system's list. Whether a word exists is asked of the iPhone's own dictionary (`UITextChecker`, American and British); which of two readings is the likelier one is ours, by how common the word is and how far the fingers were off. Nothing is corrected where the field says it wants no corrections, nor in address, e-mail, number or password fields.

**Side by side** (`testMistakesAreCorrectedAsOnTheSystemKeyboard`, iPhone Duo simulator, closed and upright, the same touches on both keyboards): 27 phrases, among them the four sentences above, came out the same on both, letter for letter. Among them are words the system leaves alone and we do too: `lol`, `gonna`, `ok`, `fastapi`, `come form work`.

**The audit's list.** `docs/evidence/autocorrect/system-duo.json` has what Apple's keyboard made of 74 phrases (taken over from the keyboard re-audit, not measured here). `theSystemsOwnAnswers` reads it with the Mac's dictionary standing in for the iPhone's. 70 come out the same. The other four are `hellow`, `xiaoyu` and `amh ere` (see below), and `importnt`, which the system left as typed and ours makes "important".

**Random letters stay.** A touch test types `Gwhyh` and a space. An earlier state of this branch made "Why" of it; the system keyboard leaves it. Now a reading may be one letter longer or shorter than what was typed, no more, and it stays.

**What it costs.** The word is read again when the space or the punctuation is typed, on the main thread. In the simulator, with a build for debugging, over 359 word ends: nine in ten took under 12 ms, 95 in 100 under 21 ms, 99 in 100 under 35 ms, one 183 ms. The dictionary's first answer after the keyboard starts took 40 to 90 ms and is asked for before the first key. The keyboard's memory with the dictionary open was 41 MB in the simulator (29 to 35 MB without). None of this was measured on a phone.

**Taking a correction back.** The brief asked that the delete key right after a correction brings back what was typed. Apple's keyboard does not do that: delete removes the space and the corrected word stays (`I like ` gives `I like`). What it does: when the corrected word is deleted and typed the same way again, it stays as typed, and is not corrected from then on (`liek`, measured on the first run; on later runs the system had learned it). Ours does the same, and remembers such words in the keyboard's own storage on the iPhone.

**Where we differ on purpose.** `hellow` (system: `yellow`), `xiaoyu` (system: `dialogue`) and `amh ere` (system: `Amy ere`) are left as typed. Pinyin syllables and common chat words are left alone. There is no bar of suggestions, no bubble to take a correction back with a tap, and no blue line under a corrected word: the first two are not built, the third only the app's own text view could draw.

**Not checked.** On a phone. With the iPhone's dictionary only the 27 phrases and the app's own tests were run; the longer lists (about 90 words that must change or must stay) ran with the Mac's dictionary. What the system learns from the user over weeks is not available to another keyboard.

## 19. The language the keyboard declares

**Before.** The keyboard declared Chinese (`zh-Hans`) and that it cannot type the letters of English alone. Seen on the iPhone Duo simulator, with the keyboard's process ended while it was on screen: Apple's Pinyin keyboard took its place in 4 of 5 tries (in the fifth the keyboard went away and ours came back with a tap on the field), and it stayed until the globe key was used. On Pinyin, English that is typed turns into Chinese. A field for English letters alone (`asciiCapable`) got Apple's English keyboard and never ours. Web address and email fields had ours already.

**Now.** It declares English (`en-US`) and that it can type the letters of English alone. With temporary builds: Apple's English keyboard stands in (2 of 2 by hand, and `testTheEnglishKeyboardStandsInWhenOursIsGone`), and a field for English letters alone has ours (`testFieldsForEnglishLettersAloneGetOurKeyboard`, with a dictation into it in `testLettersOfEnglishAloneFieldTakesADictation`). With Chinese and ASCII declared, Pinyin still stood in (2 of 2), so it is the language that decides.

**What else the declaration touches.** The word list iOS hands over (text replacements, names of contacts) had the same 31 entries under both declarations. Capitals, corrections and the dictionary do not look at it; dictation does not either. The endings a held `.com` offers go by the user's other keyboards: one occurrence of our own language is left out (`WebEndings.languages`), so a user with a Chinese keyboard keeps `.cn` and the rest, as before. In the keyboard menu the name now has "English" under it.

**What it means for the tests.** iOS remembers one keyboard per language as the one used last, and a field that asks for an English keyboard gets that one. As long as ours was Chinese, asking for `en_US` always brought Apple's. Now both are English, and after ours was used, asking for Apple's brought ours: a comparison of the keyboard with itself. So the tests set which one was used last (`E2E.useForEnglish`, served by `scripts/e2e.sh`), and `show` fails when the keyboard on screen is not the one asked for (ours has its blue button above the keys).

**Not verified.** All of it is from the simulator. On a phone, which keyboard stands in may also depend on the keyboards the user has and their order. `mul` was not tried. The limit on a keyboard's memory was not measured (in the simulator ours takes 29 to 41 MB, and the simulator enforces no limit).

## 20. Starting from nothing

iOS ends the keyboard's process when it has been out of use for a while, and the next field has to start it again.

**How long that takes.** iPhone Duo simulator, closed and upright, with touches played from the Mac at 20 a second into an app that was just opened; from the field taking the cursor to the first letter in it, 5 starts each (the first after an installation left out). Each time the process ids before and after show that the keyboard's process was a new one. An earlier round of these numbers compared with a bare keyboard whose process had not been ended, and was wrong.

| | process ended | process still there |
|---|---|---|
| BetterWisper's keyboard | 870 to 1014 ms | 484 to 565 ms |
| a keyboard with one key and nothing else | 771 to 851 ms | 423 to 542 ms |
| Apple's keyboard | 611 to 665 ms (it has no process of its own to start) | |

So any keyboard that is not Apple's is about 0.17 s behind it after a start from nothing, and ours about 0.13 s more. Of those: the process reaches our first line about 40 ms later than the bare one's (a larger program), and building the bar and the keys takes about 95 ms more than building one key. A release build measured the same as a debug build.

**What changed.** A fifth of a second after the keyboard appeared, it made its other layers, read the user's keyboards and opened the dictionary, all in one go on the main thread. A key pressed at that moment waited 65 to 80 ms for its turn (113 to 123 ms under a test, which reads the keys out). The dictionary cannot be opened on another thread: `UITextChecker` belongs to the main one. The work is now done in ten short steps with touches let in between, and the keyboard's own storage (the words the user insists on) is opened on another thread. Seven starts from nothing with touches played from the Mac, no test reading the keys: the longest step took 16 ms and the longest any key waited was 15 to 20 ms, which is what a key waits at any time. And a word that ends before the dictionary is ready asks for it there and then: it used to stay as typed.

**Tests.** `testStartedFromNothingTheFirstKeyIsNotFarBehindABareKeyboard` (ours against the one-key keyboard in `E2EBare`, process ids checked; under the test both take about 2.3 s, ours 0.1 to 0.18 s more, and the limit is 0.3 s), `testStartedFromNothingNoKeyWaitsForTheDictionary` (no step over 60 ms; and the longest any key waited, which under a test was 113 to 123 ms before and is 31 to 92 ms now, because a test reads the keys out just where the keyboard has appeared: the middle of four starts has to stay under 95), `testStartedFromNothingTheFirstWordIsCorrected`, and in the app's tests `testAWordThatEndsBeforeTheDictionaryIsReadyIsCorrected`.

**Seen on the way, not looked into yet.** With taps 50 ms apart on two keys in turn, the tap right after the first one that counts is sometimes missing after a start from nothing (`gg g g` for g and space, `ggmgm` for g and m). Apple's keyboard lost none in six tries; it was not started from nothing. It may be the way the test plays touches.

**Not checked.** On a phone: how long the process takes to start there, and how often iOS ends it.

## 21. A touch that got lost while the keyboard came up

**Seen.** With taps 50 ms apart on two keys in turn, running while the keyboard comes up, one tap near the beginning was missing: `gg g g` for g and space, `ggmgm` or `mggm` for g and m. Played from the Mac with no test reading along, iPhone Duo simulator, closed and upright: 8 of 11 starts from nothing lost one, and 1 of 3 with the keyboard's process still there. Apple's keyboard lost none in 6, and neither did a keyboard with one key in 14 (6 typing when the finger comes down, 8 when it lifts, as ours does).

**Why.** The lost touch never reached the keyboard's process: its views were not even asked where it landed. While it came up, the keyboard slid from the height iOS gives a keyboard at first (224 points here) to its own (288 points, the bar and the keys) over a fifth of a second. Until the slide was over, iOS did not send it every touch. It was not the settings of the window's gesture recognizers and not the click of the keys: without either, the touch was still lost.

**Now.** While the keyboard comes up it has its height at once. Opening and closing the keys with the button still slides. 8 of 8 starts from nothing lost nothing, and the first key can be the space as well as a letter, which it never was before.

**Tests.** `testStartedFromNothingTheLowerKeysCountAsSoonAsTheUpperOnes`: 3 of 6 starts lost a tap before the change, none of 6 after.

**What it showed in another test.** Typing "teh " over and over from the start can now begin `h teh the the`: the keyboard comes in at the h, and the space after it is no longer lost. After a stray letter the next word stays as typed, by the rule and as on the system keyboard, so `testStartedFromNothingTheFirstWordIsCorrected` does not judge that one word. (The first full run failed on exactly this, 64 of 65.)

**Not checked.** On a phone. Other ways of holding the Duo. Whether the same happens when the keys are opened with the button while typing with the other hand.
