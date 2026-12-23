---
title: 'Scheduler, mastery, plan and forecast'
type: feature
ticket: '3-1-scheduler-mastery-plan'
created: '2026-12-23'
status: built
route: full
route_source: auto
review: ''
context: ['{project-root}/docs/stories/3-1-scheduler-mastery-plan.md', '{project-root}/.specify/memory/constitution.md']
warnings: []
deferred: []
---

## Intent

**Problem:** Reviews must come just before a word is forgotten, and mastery must mean that it lasted.

**Approach:** FSRS-6; mastered after 21 days at the chosen bar; a daily plan in minutes; a forecast as a range.

## Code Map

- `Study/FSRS.swift`
- `Study/WordRecord.swift` -- proof and mastery
- `Study/Planner.swift`, `Study/Forecast.swift`

## Tasks & Acceptance

- [x] The scheduler is FSRS-6 with its default parameters. It equals `py-fsrs` 6.3.4 to 1e-9 on 500 generated histories.
- [x] A new word starts with check questions. Two right answers of different types mark it known with no lesson. A wrong answer opens its lesson.
- [x] A word is mastered when each skill of the chosen bar is passed, and passed again 21 days or more after the first pass. Changing the bar changes the count at once, from the kept answers.
- [x] The daily plan fits the chosen minutes: reviews first, then new words, then checks of assumed words.
- [x] The forecast gives a range of finish dates from the user's own pace.
- [x] Every answer is saved at once. A session continues after the app is closed.
- [x] A backup holds everything and can be restored. A damaged or foreign file is refused, and the current progress stays as it was.

## Verification

Equality with py-fsrs to 1e-9, `SessionTests`, `StoreTests`.
