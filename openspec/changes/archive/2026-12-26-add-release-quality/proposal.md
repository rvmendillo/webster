# Test the whole app and release 1.0.0

Stories: `docs/stories/5-1-ui-accessibility-performance.md`, `docs/stories/5-2-docs-ipa-release.md`. Feature: `specs/004-ios-app/`. User request: "test thoroughly".

## Why
Logic tests do not show that a screen works in landscape, at the largest text size or with VoiceOver, or that the app can be installed.

## What Changes
- UI tests for every flow on an iPhone and an iPad simulator, screenshots of every screen in every form, Apple's accessibility audit, time limits.
- An unsigned IPA from CI, install and user guides, security and testing documents, version 1.0.0.

## Constitution check
- II: what was tested, what was read by eye and what was not is written down. IV: both devices, both orientations. V: OWASP mapping.

## Impact
- New: `ios/LacunaUITests/`, `.github/workflows/`, `docs/{install,user-guide,security,testing,brand}.md`.
