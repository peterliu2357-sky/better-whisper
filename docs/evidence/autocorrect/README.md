# What the system keyboard corrects

`system-duo.json` is what Apple's English keyboard made of 74 typed phrases on the iPhone Duo simulator
(iOS 27.2, closed, upright, a plain text field without capitals at the start of a sentence). Each phrase was
typed key by key, with the space at its end. It was recorded by the keyboard re-audit of 2026-12-17 and copied
here unchanged from that session's output (`out/auto-duo.json`); nothing in it was measured for this branch.

`CorrectorTests.theSystemsOwnAnswers` reads it and says where our corrections differ.

## Words that were right, and what we made of them (2026-12-18)

`suspects-duo.json` (188 words: abbreviations, first names, words said long) and `context-duo.json` (117
phrases: names in a phrase, contractions, a space one letter off) were typed by the same re-audit on Apple's
keyboard and on ours as of main 6465668, same simulator. `system` is Apple's result, `ours_before` ours before
this change. They are copied from that session's `out/suspects-duo.json` and `out/context-duo.json`; nothing in
them was measured for this branch.

Before, ours changed 125 of the 188 words differently from Apple's, most of them words that were right:
`tim` to `time`, `cto` to `to`, `thu` to `the`, `heyyy` to `they`, `hi tim` to `hit I'm`, `it lets me` to
`it let's me`, `the nwe phone` to `then we phone`.

What the rules do now, each checked against these two files in `CorrectorTests`:

- A first name from a list of about 600 common ones gets its capital and is never another word. The phone's
  dictionary cannot say what a name is: it has `Nad`, `Btu` and 119 more of the 3769 one-slip typos of the 400
  commonest words with a capital.
- About 60 abbreviations (`cto`, `atm`, `ide`, `mit`, `thu`) stay as typed.
- A word with a letter three times in a row stays (`heyyy`, `plsss`, also `beeen`): Apple's left 60 of 60.
  With two at the end (`pleasee`, `thankss`) it is shortened; `okayy` and `yayy` stay.
- `lets` gets its apostrophe where a sentence begins with it or a verb follows (`lets go`), not in `it lets me`.
- A space is not moved into a name (`hi tim`), and not where the second word is a slip of its own after an
  everyday word (`the nwe phone` is `the new phone`, `he rold` is not `her old`).

Of those 3769 one-slip typos, 2657 became the word they came from before and 2705 do now; the 18 that no longer
do are names (`tim`, `luke`) and stretched words (`heee`).

## One slip per word, and slips around the space bar (2026-12-18)

More lists from the same re-audit, each typed on Apple's keyboard on the iPhone Duo simulator; `system` is
Apple's result, `ours_before` ours as of main 2f1107b (for `spaces` and `stretch` computed on the Mac):
`sample-duo.json` (286 words with one slip each after a word that is right), `spaces-duo.json` (249 slips
around the space bar, from their `out/spaces-apple.json`), `stretch-duo.json` (120 words said long or typed
short, from `out/stretch-apple.json`) and `context2-duo.json` (87 phrases with were, well, its, ill, id).

The rules that came out of them:

- A letter too many in front of a word, after an everyday word, where the space could be moved as well. The
  space is moved where that makes the commoner word (`tea mand` is `team and`), or where what is left cannot
  follow i, a, an, the or no as they stand (`i nthe` is `in the`, `a tthe` is `at the`, `no tthat`). Otherwise
  a letter typed twice, or one of c v b n m (the thumb takes them along with the space), is dropped and the
  word before stays: `i nneed` is `I need`, `the nbaby` is `the baby`, `see nthe` is `see the`. A key next to
  the one meant is dropped after i, a, an, the and no (`the yupdate`); after another word the space is moved
  where that makes an everyday word (`you rtime`, `late rthis`).
- A space one key late is moved back: `trains hould`, `it hink`, `looksa mazing`.
- A space one key early is moved only after a word that is none as typed, or where what is left is a long word
  (`die dhalfway`, `a numbrella`).
- A word of five letters or more is not cut to a shorter word by dropping its last letter (`fastr` is not
  `fast`); it stays unless a longer reading wins.
- `were`, `well` and `its` get their apostrophe where a sentence begins and not before the words where Apple's
  leaves them (`were there any`, `well let me think`, `in its early stages`).

Measured on the Mac with the Mac's dictionary (the iPhone's differs; single cases were checked in the
simulator, the totals were not):

| | main | now | Apple's |
|---|---|---|---|
| sample: came out as meant, of 286 | 205 | 228 | 245 |
| sample: neither meant, nor as typed, nor Apple's | 33 | 7 | |
| spaces: letter too many, word before changed, of 59 | | 3 | 0 |
| spaces: letter too many, put right, of 59 | 19 | 52 | 47 |
| spaces: space one key late, put right, of 30 | 21 | 27 | 27 |
| early-pairs: space one key early, right, of 303 | 240 | 223 | |
| early-pairs: another phrase | 9 | 24 | |
| correct-words: changed, of 764 | 48 | 7 | |
| 19,889 one-slip typos (their `bigscreen.py`): put right | 80.1% | 80.8% | |
| same: left as typed | 14.5% | 15.2% | |
| same: another word | 5.5% | 4.0% | |

`early-pairs.json` (303 pairs of everyday words with the space one key early) and `correct-words.json` (764
words and names that are right) are the re-audit's `audit/pairs.json` and `audit/names.json`; they have no
answers from Apple's keyboard.

Of the 19,889, 101 that main put right are no longer (66 of them have a letter three times and stay, as on
Apple's), and 250 are new. 4 that main left or put right now become another word: `battery diex` (does),
`the aby` (the any), `you rtwenty` (your twenty), `the nback` (the back, as on Apple's).

### Open after this change

- Missed corrections: Apple's puts right about 6 points more of one-slip typos (a missing space, a wrong first
  letter, a dropped letter: `mesage`, `thanks fo`, `keyson`).
- Still neither meant nor as typed in the sample: `thanks fo` (thanks of), `it grets` (it great), `the neach`
  (the each), `keyson` (key son), `i rtried` (I retried), `the dotor` (the door), `it sagain` (its again). All
  but `the neach` are as on main.
- A space one key early against a letter too many. The two cannot be told apart by the keys alone. Of the 303
  early pairs ours has 223 right where main had 240: the rest are a letter typed twice (`a ttwo`, `a ssoon`,
  `of ffor`) or taken along by the thumb (`see nthe`, `the nback`, `the mback`), which ours drops as Apple's
  does in the cases measured (`see nthe`, `the nback`, 27 of 27 doubled letters). The other way, three of the
  59 stray letters still change the word before: `it sagain`, `you rtwenty`, `you rtomorrow`.
- A space one key late after a word that stays a word still changes that word, as on Apple's: `feels uch`
  gives `feel such`.
- `web ooked` gives `web looked` (Apple's: `we booked`).
- Doubled last letter: Apple's leaves `heyy` and `nicee` and what it has learned; ours shortens them.
- `ask okk` gives `ask on`.

### Still different from Apple's keyboard

- Rare names. Only the ones in the sample are left alone (`Hsi`, `Kyu`, `Tal` and 15 more). Any other rare name
  still becomes the everyday word next to it.
- A word typed with shift where a sentence begins cannot be told from one the keyboard gave its capital, so
  `Harv` typed that way is treated like `harv`.
- Apple's capitalises some names we leave (`mac`, `maui`) and corrects some we capitalise or leave (`moe` to
  `more`, `jem` to `Jen`, `tue` to `the`).
- Contractions we miss: `hell be` (he'll), `shell be` (she'll), `wed like` (we'd).
- A space one letter off that we leave: `i tis` (it is), `i ma` (I am), `i twas` (it was), `go tit` (got it),
  `wha tis`. And `it sa good day`, `a nother one`, `of fthe table`, where the two keyboards differ and neither
  is clearly right.
- `mesage` stays as typed; Apple's makes it `message`.
- `dropdowns` and `frontends`: Apple's writes them as two words, ours leaves them.
