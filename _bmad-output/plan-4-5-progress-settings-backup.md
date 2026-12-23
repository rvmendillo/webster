---
title: 'Progress, Settings, reminders and backup'
type: feature
ticket: '4-5-progress-settings-backup'
created: '2026-12-23'
status: in-progress
route: full
route_source: auto
review: ''
context: ['{project-root}/docs/stories/4-5-progress-settings-backup.md', '{project-root}/.specify/memory/constitution.md']
warnings: []
deferred: []
---

## Intent

**Problem:** Progress of years must be visible and must not be lost.

**Approach:** Charts with spoken summaries, settings, Keychain, reminder, one-file backup that is checked before it replaces anything.

## Code Map

- `ios/Lacuna/Screens/ProgressScreen.swift`, `SettingsView.swift`
- `ios/Lacuna/Platform/`

## Tasks & Acceptance

- [ ] Progress shows the estimate over time with its range, the 26 letters with their share known, results by skill and by field, the streak, and the forecast.
- [ ] Settings: minutes a day, mastery bar, word sets, derived words, offensive words, target retention, reminder, Merriam-Webster key, backup, sources and licences, about.
- [ ] The key is stored in the Keychain for this device only, is never shown in full again, and can be deleted.
- [ ] The reminder is a local notification at the chosen time. When permission is refused, the app says how to allow it.
- [ ] Backup makes one `.lacuna` file. Restore shows what is in the file and asks before replacing. An optional copy goes to a folder the user picks after each session.
- [ ] "Erase progress" asks twice.

## Verification

`BackupTests`, `ScreenModelTests`, `FlowTests.testBackupEraseRestore`.
