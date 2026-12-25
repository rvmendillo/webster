---
title: 'App shell, onboarding and Today'
type: feature
ticket: '4-2-shell-onboarding-today'
created: '2026-12-23'
status: in-progress
route: full
route_source: auto
review: ''
context: ['{project-root}/docs/stories/4-2-shell-onboarding-today.md', '{project-root}/.specify/memory/constitution.md']
warnings: []
deferred: []
---

## Intent

**Problem:** The user should not have to choose what to do each day.

**Approach:** Four tabs; Today has one main button; onboarding ends with the Level test and can skip it.

## Code Map

- `ios/Lacuna/Screens/RootView.swift`, `OnboardingView.swift`, `TodayView.swift`, `SessionView.swift`

## Tasks & Acceptance

- [ ] Four tabs: Today, Tests, Words, Progress. Settings opens from Today and Progress.
- [ ] Onboarding explains the idea in three short pages, asks for minutes a day, runs the Level test, and ends with the user's gaps. It can be skipped and taken later.
- [ ] Today shows the funnel, today's plan with its length in minutes, and one main button that starts or continues the session.
- [ ] A session shows check questions, lessons and reviews, saves after every answer, and ends with a summary.
- [ ] Everything works in portrait and landscape on iPhone and iPad.

## Verification

`FlowTests` on iPhone and iPad.
