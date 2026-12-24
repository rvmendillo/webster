# Review of the branch for 1.0.0

24 December 2026, at `ecf4919`. `bmad-review` (adversarial, edge-case, verification-gap) and then the triage of `bmad-code-review`, in the main session, one lens after another, as `_bmad/custom/rules.toml` says. Read in full: `ios/LacunaKit/Sources`, `ios/Lacuna`, `ios/LacunaUITests`, the workflows. **Not read:** `data/` (the build of the word database), and the text of the specs beyond what the findings touch.

| # | Lens | Finding | Verdict | Route |
|---|---|---|---|---|
| R1 | edge-case | `SessionView` made its `SessionModel` in its `init`. SwiftUI runs that again whenever the Today screen changes, so after every answer. After the last answer the second model found no step left and ended the session. The first one then had no session to finish, and "Continue" did nothing: the last question stayed for ever and no summary came. It fits run 51537341063, where the session test on iPad answered 120 times in 51 minutes and never saw the summary. | high | patched: the model is made once, on appearing |
| R2 | edge-case | The same stop is reached when another session replaces the open one, by "Study it now" on a word's page inside a session. | medium | patched: `SessionModel.finish` shows a summary; test `testASessionThatEndsSomewhereElse` |
| R3 | verification-gap | The UI test repeated the answer to a question that did not go away, for 120 rounds. | medium | patched: `Driver.answer` fails at once |
| R4 | adversarial | A missed word with one right answer said "One more right answer takes it off your list". A missed word always gets a lesson first. | medium | patched, with a test |
| R5 | adversarial | The user guide did not name "Restore a backup". | low | patched |
| R6 | edge-case | "Study it now" and "Study these words" replace a session of the day that is still open. Its answers are kept, the rest of its steps is not. | medium | open: a choice for the owner. Proposal: the chosen words come first, then the rest of the open session |
| R7 | edge-case | `CopyFolder` ignores that a bookmark is stale. The copies can stop after the folder was moved, with a notice. | low | deferred |
| R8 | edge-case | `KeyStore.write` removes the old key before the new one is saved. When saving fails, both are gone, with a message. | low | deferred |
| R9 | adversarial | The copy to the folder is written on the main thread after each session. A slow folder holds the screen. | low | deferred |
| R10 | adversarial | A backup with the right marks but other columns passes `inspect` and is found out only when it is opened. Only a file made by hand is like that. | low | rejected |
| R11 | edge-case | Undo in Quick Sort takes the edition back, so an old overview could pass for a new one. | false | rejected: the Today screen refreshes on every change of the edition and when the cover closes |
| R12 | edge-case | `startAgain` leaves a journal beside the new file, which SQLite could play back into it. | false | rejected: SQLite deletes a journal whose database is empty |

**Verdict:** one defect that every user would have met, R1. Nothing else stops 1.0.0 but R6, which is a choice, and the UI tests, which have to pass first.
