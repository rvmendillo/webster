---
title: 'Process, constitution and CI'
type: feature
ticket: '1-1-process-constitution-ci'
created: '2026-12-23'
status: built
route: full
route_source: auto
review: ''
context: ['{project-root}/docs/stories/1-1-process-constitution-ci.md', '{project-root}/.specify/memory/constitution.md']
warnings: []
deferred: []
---

## Intent

**Problem:** Without the process of basic_bodice, requirements, specs and code drift apart.

**Approach:** Copy BMAD, Spec Kit and OpenSpec with their versions, write a constitution, and let `tests/process.test.mjs` check that stories, features and changes name each other. CI runs it.

## Code Map

- `.specify/memory/constitution.md` -- the six principles
- `tests/process.test.mjs` -- the checks
- `.github/workflows/ci.yml` -- runs them, the word database and the logic

## Tasks & Acceptance

- [x] BMAD, Spec Kit and OpenSpec are installed as skills, copied from `basic_bodice` at `7470ce4`, with this project's names.
- [x] The constitution has six principles, with no template text left.
- [x] `tests/process.test.mjs` fails when a change has no proposal, tasks or specs, when a feature has no spec, plan or tasks, when a plan skips a principle, or when a story link is missing.
- [x] `npx @fission-ai/openspec@2.4.1 validate --all --strict` passes.
- [x] CI runs the process tests, the specs check, the word database check and the `LacunaKit` tests with the coverage gate on Linux, and builds the app on macOS. Actions are pinned to commit SHAs.

## Verification

`node --test tests/*.test.mjs` and `openspec validate --all --strict`.
