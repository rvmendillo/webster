---
title: 'Working restore, fairer questions, UI checks that can be read'
type: bugfix
ticket: ''
created: '2026-12-24'
status: in-review
baseline_revision: 'eda9ba07efa1d705cf82dc6f341645cf9a264772'
route: oneshot
route_source: auto
risk: medium
review: quick
review_source: auto
lenses_ran: ['quick']
review_loop_iteration: 0
followup_review_recommended: false
context: ['{project-root}/docs/stories/4-5-progress-settings-backup.md', '{project-root}/docs/stories/3-2-twelve-question-types.md', '{project-root}/docs/stories/5-1-ui-accessibility-performance.md', '{project-root}/.specify/memory/constitution.md']
warnings: ['multiple-goals']
deferred:
  - summary: >-
      On an iPad in landscape the UI tests do not find the Today tab.
    evidence: |-
      LookTests failed at the first tab after turning, in run 51537341063. In run 51577540932 the tabs were found, as rows of the sidebar.
      What failed there was the test itself: a tab stays where it was scrolled to, and swipes jump over things on a low screen.
    location: >-
      ios/LacunaUITests/LookTests.swift
    severity: medium (unverified)
  - summary: >-
      A backup that could not be restored has to be chosen again.
    evidence: |-
      The candidate is forgotten before the restore, as it was before this change.
    location: >-
      ios/LacunaKit/Sources/LacunaKit/Models/SettingsModel.swift
    severity: low
---

<intent-contract>

## Intent

**Problem:** At `eda9ba0` the logic did not compile on Swift 6.4.3, "Restore a backup" restored nothing, some questions had no fair answer, and the UI tests failed or ran out of time with little to read.

**Approach:** Fix each at its cause, with a test, and let the UI tests print the screen when something is missing.

</intent-contract>

## Implementation Notes

- This plan was written after the code of `da94506` and `c33d347`. The owner then asked for BMAD, so the review below runs on that code.
- Restore: the dialog's binding clears `SettingsModel.candidate` as it closes, before the task of the button reads it. The UI test `testBackupEraseRestore` had found this on iPad: Today still said "Take the Level test". The dialog now gets the candidate as a value.
- A learner made by `AppModel.reopen` began again at edition 0. A restore straight after a start would have left the edition as it was, and the screens with nothing to show.
- Questions: the edit comes from the session before, which stopped before it could commit. "A native of ▢▢▢" fits every country; mutual synonyms come first; a wrong option shares no synonym with the right one.
- Compile error: the right side of `??` is a closure that changes `self`, which Swift 6.4.3 refuses in an `init` that sets constants.
- UI tests: right answers end a session sooner; the search field is always in sight; the audit leaves out 16 points under the top bar, as it did above the bottom bar.
- No Swift toolchain was at hand, so CI is the only place where this was compiled and tested.

## Plan Change Log

## Review Triage Log

### 2026-12-24 — Review pass
- verdicts: 7 findings — high 0, medium 3, low 3, false 1, maybe-false 0
- findings:
  - `[medium]` `[patch]` The audit leaves things out that `docs/testing.md` does not list, against story 5.1 point 3 — the list with reasons was added.
  - `[medium]` `[patch]` The delta specs say nothing of the new rules for synonyms, for definitions that fit many words, and for what a restore must show — scenarios were added to `questions` and `study`.
  - `[medium]` `[patch]` Constitution II asks for a new reading by eye after the questions changed — the 56 questions that the session before had printed after the same edit were read: 3 faults, written down in `docs/testing.md`.
  - `[low]` `[defer]` A failed restore forgets the chosen file — it was so before.
  - `[low]` `[patch]` The first commit blamed a tuple for the compile error — `c33d347` corrects the code and says so.
  - `[low]` `[reject]` `Masker.people` is not in `FRAME` of `data/lexicon/text.py` — the build uses `FRAME` to choose meanings and families, where "native" says something; one list would change the word database.
  - `[false]` `[reject]` The name of the right option could reach the released app — `UITESTS` is set only in the configuration of that name in `ios/project.yml`; the archive uses Release.

## Verification

**Commands:**
- `node --test tests/*.test.mjs` -- expected: all pass
- CI `logic`: `swift test --package-path ios/LacunaKit --enable-code-coverage` and `scripts/coverage-gate.py` -- expected: all pass, every line covered
- CI `simulation`: `LevelSimulationTests` -- expected: pass
- iOS `build` and `ui` on iPhone and iPad -- expected: pass

**Results so far (24 December 2026, `c33d347`):** process, words, logic with the coverage gate, and simulation pass in CI. The iOS build and the UI tests have not finished, so this plan stays in review.
