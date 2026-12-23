---
title: 'UI, accessibility and performance tests'
type: feature
ticket: '5-1-ui-accessibility-performance'
created: '2026-12-23'
status: in-progress
route: full
route_source: auto
review: ''
context: ['{project-root}/docs/stories/5-1-ui-accessibility-performance.md', '{project-root}/.specify/memory/constitution.md']
warnings: []
deferred: []
---

## Intent

**Problem:** A simulator run that nobody looks at proves little.

**Approach:** Flows and pictures of every screen in both orientations, light, dark and the largest text, with Apple's audit, on iPhone and iPad.

## Code Map

- `ios/LacunaUITests/`
- `.github/workflows/ios.yml`

## Tasks & Acceptance

- [ ] UI tests on an iPhone and an iPad simulator: onboarding to the gap list, a full session, all 16 tests, search, the word page, Merriam-Webster against a made-up server, backup then erase then restore, and closing the app in the middle of a session.
- [ ] Every screen is captured in portrait and landscape, light and dark, and at the largest text size, and looked at.
- [ ] Apple's accessibility audit passes on every screen, or each exception is listed with its reason in `docs/testing.md`.
- [ ] Search answers within 50 ms, and the first screen appears within 2 seconds on the simulator.

## Verification

The iOS workflow, and the pictures read by eye.
