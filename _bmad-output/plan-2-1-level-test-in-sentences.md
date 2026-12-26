---
title: 'A Level test with words in sentences'
type: feature
ticket: ''
created: '2026-12-26'
status: built
baseline_revision: '2addc2944e930e819165fd62e63cd446179193c1'
route: full
route_source: auto
risk: medium
review: quick
review_source: pinned
lenses_ran: ['adversarial', 'quick']
review_loop_iteration: 0
followup_review_recommended: true
context: ['{project-root}/docs/stories/2-1-level-model-and-tests.md', '{project-root}/openspec/changes/add-sentence-level-test/specs/level/spec.md', '{project-root}/.specify/memory/constitution.md']
warnings: []
deferred: []
---

<intent-contract>

## Intent

**Problem:** The Complete Level test takes about 10 minutes, and the Quick one shows bare words and trusts what is said.

**Approach:** A fourth length, "In sentences": pages of six short real sentences, on which one taps the marked words one does not know, then about ten questions about words said to be known. The owner chose this form and that the other three stay.

## Boundaries & Constraints

**Always:** Complete stays the default. The other lengths give the same results as before. The same limits in the simulation. A sentence keeps its credit.

**Never:** Level 100 from this test alone. A change of the word database or of the progress file. A Merriam-Webster query.

## I/O & Edge-Case Matrix

| Scenario | Input / State | Expected Output / Behavior |
|---|---|---|
| Happy path | Pages, then ten checks | A level with its range; the checks are counted in the result |
| Nothing tapped, all checks wrong | Knows little | The level is clearly lower than after the pages |
| All tapped | Nothing is said to be known | No check, and the test ends |
| No sentence | A word without a fitting sentence | Another word about as hard |
| Going on | After the result | The questions of the Complete test |
| Opened again | Finished test in the progress file | The same level |

</intent-contract>

## Code Map

- `ios/LacunaKit/Sources/LacunaKit/Level/LevelTest.swift` -- the test: `Length`, `Entry`, `nextPage`, `nextQuestion`, `goOn`
- `ios/LacunaKit/Sources/LacunaKit/Quiz/QuestionMaker.swift` -- `fillTheGap` chooses sentences; `fixArticle`
- `ios/LacunaKit/Sources/LacunaKit/Models/LevelTestModel.swift` -- the screen's model and `LevelResult`
- `ios/LacunaKit/Sources/LacunaKit/Study/Learner.swift` -- the start from saved answers: a test with questions makes its pages count little; checks are no such questions
- `ios/Lacuna/Screens/LevelTestView.swift` -- `page`, `isLow`, `goOn`

## Tasks & Acceptance

**Execution:**
- [x] `QuestionMaker.swift` -- a sentence for a page, and one with a made-up word
- [x] `LevelTest.swift` -- the length, its pages, the checks
- [x] `LevelTestModel.swift`, `Learner.swift` -- the screen, the result, the level after opening again
- [x] `LevelTestView.swift` -- the page
- [x] Tests, simulation, UI tests, documents

**Acceptance Criteria:** those of the OpenSpec change `add-sentence-level-test`.

## Implementation Notes

- The owner approved building in the main session, so no subagent implements this plan.

- Nine pages, not eight: with the last filter for sentences, eight missed the limit for the range (7.57% against 7.5%). Nine give 7.2%.
- The words asked after the pages are those about which the level is least sure. Their kinds leave out the ones with a sentence.
- When the app is opened again, questions about words of the pages count together with the pages. Other questions in a test still make its pages count little.
- A made-up word is put only where its ending fits the part of speech.

## Plan Change Log

## Review Triage Log

### 2026-12-26 — Review pass (`bmad-review`, adversarial, then the quick review of the build, both in the main session)
- verdicts: 13 findings — high 1, medium 6, low 4, false 2, maybe-false 0
- findings:
  - `[high]` `[patch]` After going on with questions, a wrong answer to a check could still end in level 100 — checks count for `isPerfect`, with a test.
  - `[medium]` `[patch]` Opened again, the ten questions would have made the pages count as little as those of a Complete test — `Learner` tells them apart, with a test.
  - `[medium]` `[patch]` Made-up words stood in places where their ending gave them away — matched by part of speech.
  - `[medium]` `[patch]` Sentences that explain their word, or use it as a name — filtered, with tests; 4 of 108 are left.
  - `[medium]` `[patch]` The range missed the limit after the filter — a ninth page.
  - `[medium]` `[patch]` The setup text asked for the opposite of this test — reworded.
  - `[medium]` `[patch]` "About 4 minutes" was too hopeful — 5 to 6.
  - `[low]` `[patch]` The progress bar fell from 89% to 47% at the first question — the questions are counted from the start.
  - `[low]` `[patch]` "1 of the answers were right" — reworded.
  - `[low]` `[patch]` The UI test could tap the button in place of a sentence behind it — it taps the upper three.
  - `[low]` `[reject]` Words without a short sentence never come up here, and could be less known than others of their difficulty — not to be settled without real people; said in `docs/testing.md`.
  - `[false]` `[reject]` Someone who taps nothing gets a high level — measured: 4.8, 12.1 and 27.6 where 4, 12 and 26 are true.
  - `[false]` `[reject]` The other lengths change — the simulation gives the same numbers as before for all three.

## Verification

- `swift test --package-path ios/LacunaKit --enable-code-coverage --skip LevelSimulationTests && python3 scripts/coverage-gate.py`
- `swift test -c release --package-path ios/LacunaKit --filter LevelSimulationTests`
- `node --test tests/*.test.mjs` and OpenSpec strict validation
- iPhone UI tests in CI

**Results, 26 December 2026:** all logic tests pass, 4,253 of 4,253 lines and 1,017 of 1,017 functions. The four simulations pass. The screen has not been compiled yet: that happens on the Mac in CI.

## Auto Run Result

Status: built

- A fourth Level test, In sentences: nine pages of six sentences, ten questions, its result and its screen.
- Patched: ten findings (high 1, medium 6, low 3). Rejected: three, with the reasons above.
- Follow-up review: recommended by the rule (one high finding was patched); the `bmad-code-review` before the release covers it.
- Residual risk: the screen and its UI tests run only in CI.
