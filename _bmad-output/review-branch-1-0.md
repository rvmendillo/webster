# Review of the branch for 1.0.0

24 December 2026, at `4c210d6`. `bmad-review` (adversarial, edge-case, verification-gap) and then the triage of `bmad-code-review`, in the main session, one lens after another, as `_bmad/custom/rules.toml` says. Read in full: `ios/LacunaKit/Sources`, `ios/Lacuna`, `ios/LacunaUITests`, the workflows. From `data/`: `build.py`, `verify.py` and the modules for options, gaps, sentences, passages, meanings and writing, with queries on the finished database. **Not read:** the parsers of the sources, the family and difficulty models, and the text of the specs beyond what the findings touch.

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
| R13 | verification-gap | In 320 of the 20,085 gaps of passages, the missing word also stands somewhere else in the text, so the answer can be read off the page. | medium | patched: `QuestionMaker.gaps` closes those gaps; the 88 passages with fewer than four gaps left are not used; `testPassages` checks every passage |
| R14 | adversarial | `verify.py` lists "better" and "good" among the forms to check, and then skips that pair. | low | rejected: harmless |
| R15 | adversarial | The fifteen book files are downloaded without a checksum, unlike the other sources. | low | deferred: it concerns only a new build of the database, which is checked by `verify.py` |

Queries on the finished database found nothing else: no sentence with broken letters or markup, no two options with one definition, no offensive word in a passage, and 3 of 98,267 sentences with a gap that show their word again.

**Verdict:** one defect that every user would have met, R1. Nothing else stops 1.0.0 but R6, which is a choice, and the UI tests, which have to pass first.
