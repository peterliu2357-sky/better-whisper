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
- In a word of three letters or fewer, only what a finger does by itself is corrected: a neighbouring key, two
  letters swapped, one doubled or left out. `thu` is not `the`, `teh` still is.
- A word with a letter three times in a row stays (`heyyy`, `plsss`), and so does `okayy`.
- `lets` gets its apostrophe where a sentence begins with it or a verb follows (`lets go`), not in `it lets me`.
- A space is not moved into a name (`hi tim`), not out of a word that is right (`in ot`), and not where the
  second word is two swapped letters after a word that is right (`the nwe phone` is `the new phone`).

Of those 3769 one-slip typos, 2657 became the word they came from before and 2705 do now; the 18 that no longer
do are names (`tim`, `luke`) and stretched words (`heee`).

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
