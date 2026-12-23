# Story 1.1: Process, constitution and CI

Status: in-progress

## Story
As the owner, I want the same spec-driven process as `basic_bodice`, so that every change is planned, checked and recorded.

## Acceptance Criteria
1. BMAD, Spec Kit and OpenSpec are installed as skills, copied from `basic_bodice` at `7470ce4`, with this project's names.
2. The constitution has six principles, with no template text left.
3. `tests/process.test.mjs` fails when a change has no proposal, tasks or specs, when a feature has no spec, plan or tasks, when a plan skips a principle, or when a story link is missing.
4. `npx @fission-ai/openspec@2.4.1 validate --all --strict` passes.
5. CI runs the process tests, the specs check, the word database check and the `LacunaKit` tests with the coverage gate on Linux, and builds the app on macOS. Actions are pinned to commit SHAs.

## Tasks
- [ ] Copy and adapt the tooling
- [ ] PRD, architecture, epics, stories, decisions
- [ ] Process tests
- [ ] CI workflows
