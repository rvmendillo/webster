# Project rules

- Implementation: always through BMAD (`bmad-build`, or `bmad-build-auto` when the owner has approved the plan). Spec Kit and OpenSpec give the spec and the change; BMAD builds it.
- Code review: BMAD only: `bmad-review` (adversarial) first, then the full `bmad-code-review`. Do not use the Claude `code-review` skill.
- Change process (`docs/process.md`): a BMAD story, then an OpenSpec change (`openspec-propose`) checked against the Spec Kit constitution (`.specify/memory/constitution.md`), then build, the gates, ship, and `openspec-archive-change`.
- Merriam-Webster (constitution I): never query their API from a script, a test or CI; never put their text in the repository.
- All logic goes in `ios/LacunaKit` (tested on Linux and macOS, 100% of lines). `ios/Lacuna` holds thin SwiftUI views.
- The app supports iPhone and iPad, portrait and landscape.
- The word database is built by `data/build.py` and committed only as `data/lexicon.sqlite.xz`. Never edit it by hand.

## Commands

```bash
node --test tests/*.test.mjs                                   # process and document checks
npx @fission-ai/openspec@2.4.1 validate --all --strict         # specs
uv run data/verify.py                                          # word database
ios/bootstrap.sh --no-project                                  # unpack the word database for the tests
swift test --package-path ios/LacunaKit --enable-code-coverage # logic (Linux or macOS)
python3 scripts/coverage-gate.py                               # 100% of lines and functions
ios/bootstrap.sh                                               # macOS: unpack words, make Lacuna.xcodeproj
```
