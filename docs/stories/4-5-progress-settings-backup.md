# Story 4.5: Progress, Settings, reminders and backup

Status: ready-for-dev

Spec Kit feature: `specs/004-ios-app/`. OpenSpec change: `add-ios-app`.

## Story
As a learner, I want to see how far I have come, set my own rules, and never lose my progress.

## Acceptance Criteria
1. Progress shows the estimate over time with its range, the 26 letters with their share known, results by skill and by field, the streak, and the forecast.
2. Settings: minutes a day, mastery bar, word sets, derived words, offensive words, target retention, reminder, Merriam-Webster key, backup, sources and licences, about.
3. The key is stored in the Keychain for this device only, is never shown in full again, and can be deleted.
4. The reminder is a local notification at the chosen time. When permission is refused, the app says how to allow it.
5. Backup makes one `.lacuna` file. Restore shows what is in the file and asks before replacing. An optional copy goes to a folder the user picks after each session.
6. "Erase progress" asks twice.
