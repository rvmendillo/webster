---
title: 'Documents, IPA and version 1.0.0'
type: feature
ticket: '5-2-docs-ipa-release'
created: '2026-12-23'
status: in-progress
route: full
route_source: auto
review: ''
context: ['{project-root}/docs/stories/5-2-docs-ipa-release.md', '{project-root}/.specify/memory/constitution.md']
warnings: []
deferred: []
---

## Intent

**Problem:** The owner installs the app without the App Store.

**Approach:** An unsigned IPA from CI, guides for installing and using it, a changelog.

## Code Map

- `docs/install.md`, `docs/user-guide.md`, `docs/testing.md`, `CHANGELOG.md`

## Tasks & Acceptance

- [ ] CI makes an unsigned `Lacuna.ipa` on every push to the branch.
- [ ] `docs/install.md` gives the steps to sideload it with a free Apple ID, step by step.
- [ ] `docs/user-guide.md` covers every screen, test and setting.
- [ ] `docs/security.md` maps the app to the OWASP Mobile Top 10 2024 and ASVS level 1.
- [ ] `docs/testing.md` lists every test, what was read by eye with its error rate, and what was not tested.
- [ ] `CHANGELOG.md` has 1.0.0, and the OpenSpec changes are archived.

## Verification

The IPA artifact of the iOS workflow.
