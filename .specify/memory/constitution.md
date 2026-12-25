# Lacuna Constitution

Rules every change must meet. They come from the owner's requests recorded in `docs/decisions.md`, from `CLAUDE.md` and from the terms of the data used. A plan, spec or task list that breaks one of these is wrong and is changed before any code is written.

## Core Principles

### I. Merriam-Webster's terms are obeyed (NON-NEGOTIABLE)
Merriam-Webster content comes only from its Dictionary API, with the user's own key, when the user taps to look up one word. There is no automatic, background, bulk or prefetched lookup, and never more than 1,000 a day. The reply is shown for that visit and is not written to disk, exported, backed up, logged or used to build or check the app's own word data. Their logo appears, unmodified, wherever their content appears. The app says it is independent, never claims to hold the official word list, and is not for commercial use while it uses this API. No Merriam-Webster text is in the repository, the app bundle or the tests: test replies are made up. The key is kept in the Keychain of that device only and never reaches the repository, CI, logs or backups.

### II. Every line of `LacunaKit` is tested, and so is the content
All logic lives in `ios/LacunaKit`, and 100% of its lines and functions are covered by tests. New code comes with its tests in the same change. The word database has its own checks (`data/verify.py`), and samples of families and questions are read by eye, with the error rate written down in `docs/testing.md`.

### III. Numbers are honest
An estimate is shown with its range. A word counts as mastered only on the evidence the chosen bar asks for. A word assumed known is labelled as assumed and is tested by random checks. Claims about the level test and the assumed words are proven on simulated learners, including ones that do not fit the model.

### IV. Works on iPhone and iPad, offline, in both orientations, for everyone
Every feature except the Merriam-Webster lookup works with no network. Portrait and landscape, light and dark, up to the largest text size, with VoiceOver labels and 44-point targets. Nothing depends on colour alone.

### V. Security by OWASP
Every feature is mapped in `docs/security.md` (Mobile Top 10 2024, ASVS level 1). Progress is stored with file protection, the key in the Keychain. The only network call is the lookup in principle I, over HTTPS. A restored backup is checked before it replaces anything. The app contains no third-party code, no analytics and no tracking. What fails, fails closed and says so.

### VI. Open data, credited
Every word, meaning, sentence and passage comes from a source whose licence allows it, listed in `data/sources.json` with its address, checksum and licence, stored with the row it gave, and credited in the app and in `docs/data-sources.md`. Data that may not be redistributed is never committed; it may only help to choose numbers, and `docs/data-sources.md` says so. Offensive words are marked, and are left out of tests unless the user asks for them.

## Process

- **BMAD** owns the product level: PRD, architecture, epics and stories (`docs/`, `_bmad-output/`).
- **Spec Kit** owns this constitution and each larger feature's spec, plan and tasks (`specs/<feature>/`).
- **OpenSpec** owns each change: `openspec/changes/<id>/` (proposal, delta specs, tasks), archived into the living specs in `openspec/specs/` when it ships.
- Code review: BMAD only (`bmad-review`, then `bmad-code-review`); the Claude `code-review` skill is not used (`CLAUDE.md`).

## Release gates

Process tests, OpenSpec strict validation, `data/verify.py`, `LacunaKit` tests at 100% coverage, and the UI tests on an iPhone and an iPad simulator all pass; screenshots are looked at in both orientations; the version is the same in `ios/project.yml` and `CHANGELOG.md`; `docs/decisions.md` is up to date; no key, progress data or Merriam-Webster text is in the repository.

**Version**: 1.0.0 | **Ratified**: 2026-12-23 | **Last Amended**: 2026-12-23
