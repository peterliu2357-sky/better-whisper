# What the system keyboard corrects

`system-duo.json` is what Apple's English keyboard made of 74 typed phrases on the iPhone Duo simulator
(iOS 27.2, closed, upright, a plain text field without capitals at the start of a sentence). Each phrase was
typed key by key, with the space at its end. It was recorded by the keyboard re-audit of 2026-12-17 and copied
here unchanged from that session's output (`out/auto-duo.json`); nothing in it was measured for this branch.

`CorrectorTests.theSystemsOwnAnswers` reads it and says where our corrections differ.
