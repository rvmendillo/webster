# Story 5.1: UI, accessibility and performance tests

Status: ready-for-dev

Spec Kit feature: `specs/004-ios-app/`. OpenSpec change: `add-release-quality`.

## Story
As the owner, I want the app tested on iPhone and iPad in every orientation and text size, so that I can trust it.

## Acceptance Criteria
1. UI tests on an iPhone and an iPad simulator: onboarding to the gap list, a full session, all 16 tests, search, the word page, Merriam-Webster against a made-up server, backup then erase then restore, and closing the app in the middle of a session.
2. Every screen is captured in portrait and landscape, light and dark, and at the largest text size, and looked at.
3. Apple's accessibility audit passes on every screen, or each exception is listed with its reason in `docs/testing.md`.
4. Search answers within 50 ms, and the first screen appears within 2 seconds on the simulator.
