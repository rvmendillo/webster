# Testing

## What runs, and where

| What | Command | Where |
|---|---|---|
| Process: stories, specs and changes name each other; no Merriam-Webster text; no secret | `node --test tests/*.test.mjs` | here, CI |
| Specs | `npx @fission-ai/openspec@2.4.1 validate --all --strict` | here, CI |
| Images fit the shapes and colours | `node scripts/brand-assets.mjs --check` | here |
| The finished word database: 40 rules on integrity, sets, sentences, options, licences | `python3 data/verify.py` | here, CI |
| The code that builds it: 75 tests on small made-up inputs | `uv run data/test_lexicon.py` | here, CI |
| `LacunaKit`: 171 tests, every line and every written function | `swift test … && python3 scripts/coverage-gate.py` | Linux, CI |
| The app: compile, unsigned IPA, UI tests on iPhone and iPad | `.github/workflows/ios.yml` | macOS, CI |

The UI tests are three groups, each on an iPhone and an iPad simulator: `FlowTests` (what a user does), `LookTests` (pictures of every screen in both orientations, light, dark, largest text) and `AuditTests` (Apple's accessibility audit).

The compiler makes a function of every fallback after `??`. Those that cannot occur are counted and printed by the coverage gate, but do not fail it.

## Accuracy of the Level test

1,000 simulated learners took each test: honest ones, careless ones who tap words they do not know, and learners whose knowledge does not follow the model.

| | Goal | Short | Full |
|---|---|---|---|
| Median error, share of the dictionary | 3% or less | 2.0% | 1.9% |
| Median error of over-claimers | | 3.0% | 2.4% |
| The 90% range holds the truth | 85% or more | 93% | 93% |
| Assumed-known words that are not known | 5% or less | 1.6% | 1.6% |

Simulated learners are not people. They show that the arithmetic works, not that every real learner is measured this well. Someone who claims every word, made-up ones included, gets no level from it.

## Schedule

FSRS-6 gives the same numbers as `py-fsrs` 6.3.4 to 1e-9 on 500 generated histories (`scripts/fsrs-histories.py`).

## Questions

For 5,000 words drawn at random per kind, or all there are, a test checks: one right answer, distinct options, no synonym among the wrong ones, no answer given away. About 1% of the families to study can only be asked by writing them.

## Read by eye

One reader, the author of the build, on 23 December 2026. A fault is a question or an entry that I would not want to be asked.

| What | Read | Faults | What was done |
|---|---|---|---|
| Words, six kinds of question | 84 | 2 (2%) | none |
| Fill the gap, Which meaning, Right use | about 60 | 3 (5%) | none |
| New members of families | 75 | 3 (4%) | the causes were fixed |
| Main meanings of the words that learners meet first | about 1,700 | about 60 (4%) | the right meaning was chosen in `data/meanings.tsv` |
| First 200 study words of a middling learner | 200 | 0 because of a name or an inflected form | |

## Not tested

- Installing on a real iPhone.
- How the spoken words sound.
- Whether a reminder arrives.
- A live Merriam-Webster lookup. Their terms allow no automated queries, so tests use made-up replies in their documented format.
