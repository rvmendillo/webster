---
title: 'A Level test that moves the level'
type: bugfix
ticket: ''
created: '2026-12-25'
status: in-review
baseline_revision: '3334c4f8eb22a4c49aa9e4742af6b12dc0663c87'
route: oneshot
route_source: auto
risk: medium
review: quick
review_source: auto
lenses_ran: ['quick']
context: ['{project-root}/docs/stories/2-1-level-model-and-tests.md', '{project-root}/.specify/memory/constitution.md']
---

<intent-contract>

## Intent

**Problem:** The owner answered several questions of the Level test right, one after another, and the level did not rise.

**Approach:** Let a Level test measure anew. What was answered before says where to begin, and no more.

</intent-contract>

## Cause

`LevelTest` began with the learner's whole model, in which up to 400 answers count in full, and beyond 400 each new answer counted for less than the ones before it. The arithmetic was repeated in Python with the word database:

| Before the test | 10 right in a row | 20 right in a row |
|---|---|---|
| Nothing answered | about +9 | about +18 |
| 400 answers | +0.7 | +1.2 |
| 1,000 answers | +0.8 | +1.3 |
| 3,000 answers | +0.1 | +0.2 |

A learner who had really improved, from 26 to 40 of 100, was measured 12 points too low, outside the range that the test gave.

## Change

- `LevelModel.fade` scales everything known so far to the weight of 20 answers. `LevelTest` does so when it begins.
- `Learner.measured` takes over the model of the finished test. Before, the result came from all answers again, so it would have hidden what the test found.
- A result now keeps how long the test took. When the app opens, `LevelModel(older:evidence:)` gives answers from before the last test the same small weight. Results from older versions have no length and change nothing.
- A test that is left half way does not fade anything: its answers join the others.
- `Level.exactGrade` shows one decimal while questions are asked.

With 20, ten right answers in a row raise the level by 4 to 5 points after 1,000 old answers, and each of them can be seen. With 40 they raise it by 3, and with 0 the first few answers throw the level about. The error of the test did not differ between 10, 20 and 40.

## Checks

- `testOldAnswersFadeBeforeATest`, `testALongHistoryDoesNotHoldTheLevelBack`, `testATestAfterManyAnswers`
- `testASecondTestAsksOtherWords` said that a second test narrows the range of the first. That was the old promise. It now asks for a range as narrow as one test gives.
- The simulated learners start with no history, so their limits are unchanged.

## Quick review

| Finding | Verdict |
|---|---|
| The level can fall after a test, when older answers were kinder than the person is today | intended: the test is the better witness |
| Assumed words follow the level, so the list of gaps can grow or shrink after a test | intended, as before |
| A test that the owner took before this change keeps its old result | noted: take the test once more |
| Going on after a Quick test ends the same test twice | fine: both results have the same beginning, and the model of the test is taken over again |
