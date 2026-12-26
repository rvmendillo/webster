# Implementation Plan: The iOS app

**Branch**: `claude/gallant-pasteur-15sg66` | **Date**: 2026-12-23 | **Spec**: [spec.md](./spec.md)

## Summary
SwiftUI views over observable models from `LacunaKit`. A view shows what its model says and passes taps back. Only Keychain, speech, notifications and file pickers live in the app target.

## Technical Context
- **Language**: Swift 6, SwiftUI, iOS 26.0, iPhone and iPad; project made by XcodeGen from `ios/project.yml`
- **Dependencies**: none
- **Testing**: view models with XCTest on Linux; XCUITest on `macos-26-intel` with an iPhone and an iPad simulator; `performAccessibilityAudit()`
- **Size**: the word database is unpacked by `ios/bootstrap.sh` into the app bundle

## Constitution Check
- **I (Merriam-Webster's terms)**: one request per tap, a daily counter, memory only, their logo unchanged, the independence notice. Tests use made-up replies from a local server. PASS
- **II (tested)**: logic in the package at 100% of lines; flows by UI tests on both devices. PASS
- **III (honest numbers)**: every estimate on screen has its range or says how sure it is. PASS
- **IV (offline, devices, accessible)**: only the Merriam-Webster lookup uses the network. Orientation, text size, VoiceOver and contrast are tested. PASS
- **V (OWASP)**: `docs/security.md` maps the Mobile Top 10 and ASVS level 1. PASS
- **VI (open data, credited)**: *Sources and licences* lists every source from the database. PASS

## Design

| Screen | Model | Notes |
|---|---|---|
| Onboarding | `OnboardingModel` | three pages, minutes, Level test, gaps |
| Today | `Today`, made from `Overview` | funnel, plan, main button, streak |
| Session | `SessionModel` | question, feedback, lesson, summary |
| Tests | `Test` with `AppModel.lastResult`, `TestModel`, `LevelTestModel`, `QuickSortModel` | groups, choice of words, result |
| Words | `WordsModel`, `WordModel` | search, A to Z, filters, page, Merriam-Webster |
| Progress | `ProgressModel` | charts drawn with Swift Charts, with a spoken summary |
| Settings | `SettingsModel` | sets, bar, reminder, key, backup, sources |

**Brand.** Name *Lacuna*; the mark is a page with one missing piece in marigold. Colours: ink navy, marigold, cream. Headwords in the system serif (New York), the rest in the system font. `scripts/brand-assets.mjs` draws the icon and marks from one SVG source.

**Layout.** `TabView` with the adaptable sidebar style on iPad. Content is limited to a readable width. In landscape, a question and its options stand side by side.

**UI tests** use a build configuration of their own, `UITests`, with the real word database, a clock that can be set, prepared progress and made-up Merriam-Webster replies (`Platform/Rehearsal.swift`). The release has none of it.
