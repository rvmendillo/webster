---
title: 'Tests'
type: feature
ticket: '4-3-tests'
created: '2026-12-23'
status: in-progress
route: full
route_source: auto
review: ''
context: ['{project-root}/docs/stories/4-3-tests.md', '{project-root}/.specify/memory/constitution.md']
warnings: []
deferred: []
---

## Intent

**Problem:** Sixteen tests need one way to choose, take, leave and learn from them.

**Approach:** One setup, question and result screen for all tests of questions; screens of their own for the Level test and Quick Sort.

## Code Map

- `ios/Lacuna/Screens/TestsView.swift`, `QuestionView.swift`, `LevelTestView.swift`, `QuickSortView.swift`

## Tasks & Acceptance

- [ ] The Tests tab lists all 16 tests in three groups, My level, Words and Context, and the game Pairs under Play. Each shows what it measures, its length and the last result.
- [ ] Word and context tests can use the words being learned, the gaps, or any words of the chosen sets.
- [ ] A wrong answer shows the right one and the word's meaning, with a link to the word page.
- [ ] A result shows the score, the time and the words missed, and offers to study them.
- [ ] Leaving a test early asks first and keeps the answers given.

## Verification

`FlowTests.testEveryTest`.
