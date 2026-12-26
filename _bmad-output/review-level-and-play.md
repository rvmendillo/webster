# Review: the level of all words, and things to play with

25 December 2026, commits `eda9ba0..c94e8ea`. The full `bmad-code-review` (thorough), in the main session, one lens after another, as `_bmad/custom/rules.toml` says. The owner asked for this one only, without `bmad-review` before it. Read in full: the change, `ios/LacunaKit/Sources` except the parts of the question maker and of FSRS that the change does not touch, the screens it touches, Settings, the word page, `ios/Lacuna/Platform`, the UI test driver and the coverage gate. **Not read:** the Python code that builds the database, and the end of the reader of Merriam-Webster's replies.

| # | Lens | Finding | Verdict | Route |
|---|---|---|---|---|
| F1 | edge-case | A Level test that was begun and left took the pages of the finished test before it away: when the app was opened again, the level went from 14 to 23 and its range became five times as wide. | high | patched; `testATestThatWasLeftDoesNotSpoilTheOneBefore` failed before |
| F2 | edge-case | Today worked its numbers out in the background and showed them whatever had changed meanwhile. After a restore or an erase the old state could come up again. It fits the UI test of the restore, which saw "Take the Level test" after it. | high | patched; `testOldNumbersAreNotShown` failed before |
| F3 | intent | The word of the day and Pairs showed meanings of words that were still to be checked. A right answer in the check would then prove only that the meaning had just been read. | high | patched: the user says first whether they know the word; Pairs uses known and learned words |
| F4 | verification-gap | The app did not compile on the Mac: `Theme.swift` read the setting for less motion inside a closure that may run anywhere. The tests on Linux do not build the screens. | high | patched |
| F5 | edge-case | "Play again" started two games at once, and the second replaced the cards under the player's finger. | medium | patched |
| F6 | edge-case | A card that was dragged in Pairs was first tried with a card chosen before, and could count a wrong pair that nobody made. | medium | patched, with a test |
| F7 | edge-case | A double tap on "I know these" also answered the next page, with none of its words known. | high | patched: the button waits 0.6 seconds on a new page |
| F8 | edge-case | The card of Quick Sort left no room for the buttons on a phone on its side. | medium | patched; the UI test now turns the phone |
| F9 | edge-case | A drag that the system interrupted left the card of Quick Sort where it was. | low | patched |
| F10 | intent | Someone with every question right but untapped words on the pages gets 99 and was not told why. | medium | patched |
| F11 | blind | Today worked out the list of gaps twice after every answer. | low | patched |
| F12 | blind | "Study it now" and "Study these words" replace a session that is still open. Known as R6 of the review before. | medium | decided by the owner and patched: the chosen words first, then the rest of the session; tests `testChosenWordsComeFirst`, `testAWordChosenInsideASession` |
| F13 | edge-case | The number at the end of a test and the one on Today can differ by one, because Today also counts single words that were missed or learned. | low | rejected: both are right, and hiding it would need another number |
| F14 | edge-case | On the two days a year when clocks change, the time of the reminder is shown an hour off in Settings. The reminder itself comes on time. | low | rejected |
| F15 | intent | Level 100 after a perfect test rests on 40 to 150 questions out of 83,284 families. | false | the owner asked for it; the result says "as far as a test can tell" |

**Verdict:** twelve findings patched, two of them proved by tests that failed before. The screens still have to compile and pass their UI tests on the Mac.
