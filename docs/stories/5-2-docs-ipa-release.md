# Story 5.2: Documents, IPA and version 1.0.0

Status: ready-for-dev

Spec Kit feature: `specs/004-ios-app/`. OpenSpec change: `add-release-quality`.

## Story
As the owner, I want an app file I can install and a guide for it.

## Acceptance Criteria
1. CI makes an unsigned `Lacuna.ipa` on every push to the branch.
2. `docs/install.md` gives the steps to sideload it with a free Apple ID, step by step.
3. `docs/user-guide.md` covers every screen, test and setting.
4. `docs/security.md` maps the app to the OWASP Mobile Top 10 2024 and ASVS level 1.
5. `docs/testing.md` lists every test, what was read by eye with its error rate, and what was not tested.
6. `CHANGELOG.md` has 1.0.0, and the OpenSpec changes are archived.
