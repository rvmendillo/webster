# How changes are made: BMAD, Spec Kit and OpenSpec

The process is the one used in `basic_bodice`. Three spec-driven frameworks work together. Each owns one layer, and all three are installed as Claude Code skills in this repository (`.claude/skills/`), so they appear in every session.

| Layer | Framework | Lives in | Claude Code skills |
|---|---|---|---|
| Product: PRD, architecture, epics, stories, reviews | **BMAD** | `docs/`, `_bmad-output/`, `_bmad/` | `bmad-*` (for example `bmad-build`, `bmad-code-review`) |
| Rules every change must meet | **Spec Kit** constitution | `.specify/memory/constitution.md` | `speckit-constitution` |
| Larger features: spec, plan, tasks | **Spec Kit** | `specs/<feature>/` | `speckit-specify`, `speckit-clarify`, `speckit-plan`, `speckit-tasks`, `speckit-analyze`, `speckit-implement` |
| Each change, and the living specs | **OpenSpec** 2.4.1 | `openspec/changes/<id>/`, `openspec/specs/` | `openspec-propose`, `openspec-apply-change`, `openspec-archive-change`, `openspec-explore` |

## The flow

1. **Request to story.** A user request becomes a BMAD story in `docs/stories/`, and a line in `docs/decisions.md`.
2. **Proposal.** `openspec-propose` writes `openspec/changes/<id>/` with a proposal, delta specs (ADDED, MODIFIED or REMOVED requirements) and tasks. The proposal names the story and the constitution principles it touches. For a large feature, run `speckit-specify`, `speckit-plan` and `speckit-tasks` first, and link the result.
3. **Check.** `npx @fission-ai/openspec@2.4.1 validate --all --strict` must pass; `speckit-analyze` for Spec Kit features.
4. **Build.** `bmad-build` (or `bmad-build-auto` for a plan the owner has approved) works through the tasks. Tests come with the code.
5. **Gate.** The commands in `CLAUDE.md`, then CI. Reviews run through `bmad-review` (adversarial), then `bmad-code-review` (full).
6. **Ship.** Version in `ios/project.yml` and `CHANGELOG.md`, decisions, screenshots looked at, IPA from CI (`docs/install.md`).
7. **Archive.** `openspec-archive-change` merges the delta specs into `openspec/specs/` and moves the change to `openspec/changes/archive/`.

The tools themselves are not part of the app. They were copied from `basic_bodice` at commit `7470ce4`; `skills-lock.json` gives each skill's source and checksum. To refresh them: `uvx --from git+https://github.com/github/spec-kit.git specify init --here --force --non-interactive --integration claude --script sh --ignore-agent-tools` and `npx @fission-ai/openspec@2.4.1 init --tools claude --scope project`. Read what they change before committing.

## Side by side, not colliding

Each framework keeps to its own files, and a test (`tests/process.test.mjs`) checks it:

| Framework | Writes to | Never writes to |
|---|---|---|
| BMAD | `_bmad/` (config), `_bmad-output/` (plans, reviews), `docs/stories/`, `docs/*.md` | `specs/`, `openspec/` |
| Spec Kit | `.specify/` (constitution, templates), `specs/NNN-name/` | `openspec/`, `_bmad*` |
| OpenSpec | `openspec/changes/`, `openspec/specs/` | `specs/`, `_bmad*` |

They link instead: an OpenSpec proposal and a Spec Kit spec each name their BMAD story, and each plan's Constitution Check covers every principle. Skill names are unique (`bmad-*`, `speckit-*`, `openspec-*`).

## Reviews without subagents

The owner approved the plan for 1.0 with reviews run in the main session. Each review lens is run one at a time, and its findings are written in the story's plan (`_bmad-output/plan-*.md`, Review Triage Log) before the next lens starts. `_bmad/custom/rules.toml` holds this rule.
