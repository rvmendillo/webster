---
title: 'The word of the day stays, whole text in landscape, no swearing definitions'
type: bugfix
ticket: ''
created: '2026-12-26'
status: in-review
baseline_revision: '0c36cfcdc78a4f367abb6b72ef1b1e55b6cbc61d'
route: oneshot
route_source: auto
risk: low
review: quick
review_source: auto
lenses_ran: ['quick']
review_loop_iteration: 0
followup_review_recommended: false
context: ['{project-root}/docs/stories/4-2-shell-onboarding-today.md', '{project-root}/docs/stories/1-2-word-database.md', '{project-root}/.specify/memory/constitution.md']
warnings: ['multiple-goals']
deferred: []
---

<intent-contract>

## Intent

**Problem:** iOS run 51870112368 on `0c36cfc` failed in `testPairsAndTheWordOfTheDay` on iPhone. Its video shows "I don't know it" tapped on "collate", and the card changing to "allure" without the meaning of "collate". Its pictures show two more faults: text on Today cut short in landscape, and a question with the definition "Arse" while offensive words are off.

**Approach:** Keep the word that was chosen for the day. Give both halves of a landscape page the height they ask for. Count a word as offensive when the definition a test would use swears.

</intent-contract>

## Implementation Notes

- Cause of the first fault: the word was drawn again from the 400 most useful gaps at each look. An answer moves the level, so another word can enter the 400 and win the draw. The choice (day, spelling, questions asked before it) is now saved in the progress file. No new version of the file is needed: older apps ignore the setting.
- The word gives way only when it is taught, asked in a test, skipped, or no longer in the chosen sets.
- A word already met today is not chosen, so its card never opens with an old claim.
- `SideBySide` was offered less height than its halves wanted, although the page scrolls.
- 16 words became offensive, among them "aris", "freaking" and "snafu". They stay in the dictionary and in the count of families.

## Review Triage Log

### 2026-12-26 — Review pass
- verdicts: 3 findings — high 0, medium 2, low 1, false 0, maybe-false 0
- findings:
  - `[medium]` `[patch]` The first version kept a word only if it had never been asked, so a gap missed in an old test still jumped — the number of questions is saved with the choice.
  - `[medium]` `[patch]` A skipped word stayed on the card — it leaves now.
  - `[low]` `[patch]` The first pattern for swearing also matched "arsenic", "shittah" and "a bitch hound" — it names whole words now, with tests for these.

## Verification

- `testTheWordOfTheDay` and `testTheWordOfTheDayStaysAfterItsAnswer` in `ScreenModelTests`; `test_offensive_words` in `data/test_lexicon.py`; `data/verify.py`
- `testPairsAndTheWordOfTheDay` and the landscape pictures, on iPhone and iPad in CI
