# Testing

## What runs, and where

| What | Command | Where |
|---|---|---|
| Process: stories, specs and changes name each other; no Merriam-Webster text; no secret | `node --test tests/*.test.mjs` | here, CI |
| Specs | `npx @fission-ai/openspec@2.4.1 validate --all --strict` | here, CI |
| Images fit the shapes and colours | `node scripts/brand-assets.mjs --check` | here |
| The finished word database: 40 rules on integrity, sets, sentences, options, licences | `python3 data/verify.py` | here, CI |
| The code that builds it: 75 tests on small made-up inputs | `uv run data/test_lexicon.py` | here, CI |
| `LacunaKit`: every line and every written function | `swift test … && python3 scripts/coverage-gate.py` | Linux, CI |
| The app: compile, unsigned IPA, UI tests on iPhone and iPad | `.github/workflows/ios.yml` | macOS, CI |

The UI tests are three groups, each on an iPhone and an iPad simulator: `FlowTests` (what a user does), `LookTests` (pictures of every screen in both orientations, light, dark, largest text) and `AuditTests` (Apple's accessibility audit).

The compiler makes a function of every fallback after `??`. Those that cannot occur are counted and printed by the coverage gate, but do not fail it.

### What the accessibility audit leaves out

`AuditTests` fails for everything that Apple's audit finds, except:

| Left out | Why |
|---|---|
| The system's navigation bar, tab bar, search field and keyboard | Apple draws them. The button at the lower edge ("Next", "Got it") is audited itself, but not what it covers. |
| What those bars cover at that moment, and beyond their edge: 60 points above the tab bar and the keyboard, 40 below the title, 16 above a button at the bottom | The system dims and blurs the text there. The same text is audited where it is free. |
| Clipped text on iPad, but for the screens without a tab bar at the largest text size | For this the audit changes the text size of the running app. The floating tab bar of iPadOS then lays itself out without end (seen in samples of 25 December 2026), and rows that were not drawn again count as clipped. At the largest size this did not happen each time, but it did on the Words tab. On iPhone every screen is audited; on iPad the pictures of the four tabs were looked at. |
| Findings that name no element | There is nothing to look at. |

Open: on iPad at the largest text size the tests also stalled twice outside that audit, once on the Words tab and once in landscape, while the app used little of the processor. The cause is not known. One suspect is gone: no page lays out a lazy grid any more. The job shows what the app does when it is busy for 100 seconds, or when the tests write nothing for three minutes.

On iPhone the same happened once, on 26 December 2026: `testDark` stood still for 40 minutes inside Apple's contrast check on the Words tab, until its time limit. Samples show the app idle, with no use of the processor and its main thread waiting for input, so the test tool stood still and not the app.

### Results for 1.0.0

| Device | Build | Result |
|---|---|---|
| iPhone 17 Pro | `6992b2d` | 13 of 14 pass. The other is the stalled `testDark` of `AuditTests`. It passed on `0c36cfc`, the build before, whose colours are the same. |
| iPad | `5ab4a5b` | 14 of 14 pass. The builds after it have no full result on iPad: no free Mac, or the owner said to skip it. |

After `6992b2d` one thing in the app changed: at the largest text sizes, on a phone on its side, the button of the word pages of the Level test comes after the words. It left almost no room for them before.

## Accuracy of the Level test

1,000 simulated learners took each test: honest ones, careless ones who tap words they do not know, and learners whose knowledge does not follow the model.

| | Goal | Quick | Complete | Deep |
|---|---|---|---|---|
| Words and questions, on average | | 96 | 88 | 162 |
| Median error, share of the dictionary | 3% or less | 1.9% | 2.2% | 1.7% |
| Median error of over-claimers | | 2.6% | 2.3% | 1.8% |
| Half of the 90% range | | 6.2% | 7.2% | 5.4% |
| The 90% range holds the truth | 85% or more | 92% | 93% | 94% |
| Assumed-known words that are not known | 5% or less | 1.7% | 2.0% | 1.9% |

Someone who gets everything right ends at 99% of all words or just under it, whatever they had answered before, and the app calls that level 100. One mistake gives 99 at most.

The Quick test is as exact as the Complete one here because the simulated learners judge their own knowledge well. The Complete test does not depend on that. The dictionary is all 83,284 families.

Simulated learners are not people. They show that the arithmetic works, not that every real learner is measured this well. Someone who claims every word, made-up ones included, gets no level from it.

## Schedule

FSRS-6 gives the same numbers as `py-fsrs` 6.3.4 to 1e-9 on 500 generated histories (`scripts/fsrs-histories.py`).

## Questions

For 5,000 words drawn at random per kind, or all there are, a test checks: one right answer, distinct options, no synonym among the wrong ones, no answer given away. About 1% of the families to study can only be asked by writing them.

## Read by eye

One reader, the author of the build, on 23 to 25 December 2026. A fault is a question or an entry that I would not want to be asked.

| What | Read | Faults | What was done |
|---|---|---|---|
| Words, six kinds of question | 84 | 2 (2%) | none |
| Fill the gap, Which meaning, Right use | about 60 | 3 (5%) | none |
| Synonym and Odd one out, made again on 24 December after three causes were fixed | 56 | 3 (5%) | none: *malleable* asks for *tensile*, *hoecake* also fits *griddlecake*, *bad* counts as a synonym of *high-risk* |
| New members of families | 75 | 3 (4%) | the causes were fixed |
| Main meanings of the words that learners meet first | about 1,700 | about 60 (4%) | the right meaning was chosen in `data/meanings.tsv` |
| First 200 study words of a middling learner | 200 | 0 because of a name or an inflected form | |
| Ten kinds of question, eight of each, on 25 December | 80 | 4 (5%) | *cabernet* hid so many words that two options could not be read: a definition now keeps two words that say something for each hidden one. Not fixed: *ka* has *ha* as its opposite, *nalla* is a person's name in its sentence, the *blaze* of the sun is a glare and not a flame |
| Passages, on 25 December | 32 | 1 (3%) | none: a scanned book with two misspelled words |
| Members of 25 families, on 25 December | 103 | 2 (2%) | none: *scrunch* and *scrunchy* count as family of *crunch* |

Another 336 questions of twelve kinds were read on 24 December to find faults, which were then fixed. The faults were not counted, so there is no rate for them.

## Not tested

- Installing on a real iPhone.
- How the spoken words sound.
- Whether a reminder arrives.
- A live Merriam-Webster lookup. Their terms allow no automated queries, so tests use made-up replies in their documented format.
