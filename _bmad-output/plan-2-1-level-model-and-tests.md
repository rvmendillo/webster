---
title: 'The level model and the level tests'
type: feature
ticket: '2-1-level-model-and-tests'
created: '2026-12-23'
status: built
route: full
route_source: auto
review: ''
context: ['{project-root}/docs/stories/2-1-level-model-and-tests.md', '{project-root}/.specify/memory/constitution.md']
warnings: []
deferred: []
---

## Intent

**Problem:** A long test is not taken, and a short one can be fooled by people who say they know every word.

**Approach:** A Bayesian model of ability, slope and false claims. Complete and Deep: questions that follow the answers. Quick: 8 pages of 12 words with 2 made-up ones. The result is a range, set beside exams and native speakers.

## Code Map

- `Level/LevelModel.swift` -- the estimate
- `Level/LevelTest.swift` -- pages and questions
- `Level/Comparison.swift` -- how it compares

## Tasks & Acceptance

- [x] The Level test has three lengths. Complete: two pages of words, then up to 70 questions that follow the answers, half of them in sentences, with the level so far on the screen. Deep: up to 150 questions. Quick: eight pages of twelve words, on which the learner only taps the words they know; it can go on with questions. The level goes from 0 to 100 over every family, 100 means every word: a Complete or Deep test without one mistake, which climbs to the hardest words there are, or proof of every family.
- [x] Two words on each page are made up. Tapping them lowers the result, and the result says so.
- [x] The result says how many words of the chosen sets are known, with a 90% range.
- [x] The Dictionary Audit takes 50 random words from the whole dictionary and gives the score with its margin of error.
- [x] The Field test takes 20 words from one subject field and sets the level for that field.
- [x] On 1,000 simulated learners, for both lengths, the median error is 3% of the dictionary or less, and the 90% range holds the truth at least 85% of the time. The learners include some who claim words they do not know, and some whose knowledge does not follow the model.
- [x] The result is compared with the levels of the Common European Framework, with exams or school systems of at least eight countries, and with native speakers aged 20 and 60. Every number has a published source, and the screen says that the comparison is about vocabulary only.

## Verification

`LevelSimulationTests`: 1,000 learners per form.
