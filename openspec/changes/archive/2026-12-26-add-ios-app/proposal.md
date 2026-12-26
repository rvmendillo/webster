# Add the iOS app

Stories: `docs/stories/4-1-brand.md`, `4-2-shell-onboarding-today.md`, `4-3-tests.md`, `4-4-words-and-merriam-webster.md`, `4-5-progress-settings-backup.md`. Feature: `specs/004-ios-app/`. User request: "create me a native ios with branding".

## Why
The logic needs an app that is a pleasure to open every day, on iPhone and iPad.

## What Changes
- The Lacuna brand: mark, icons, colours, type.
- Onboarding, Today, Tests, Words, Progress and Settings.
- The word page, with the official Merriam-Webster entry on request for users with their own key.
- Reminders, spoken words, backup to a file or a folder.

## Constitution check
- I: one request per tap, memory only, logo unchanged, independence notice. III: every estimate has its range. IV: portrait and landscape, iPhone and iPad, VoiceOver, largest text. V: key in the Keychain, files protected. VI: sources and licences screen.

## Impact
- New: `ios/Lacuna/`, `ios/project.yml`, `ios/bootstrap.sh`, `scripts/brand-assets.mjs`, `MerriamWebster/` and `Models/` in `ios/LacunaKit`.
