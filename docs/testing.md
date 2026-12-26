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

On iPad, on 26 December 2026, the app stayed at full use of the processor after the check for clipped text on "Write the word", at the largest text size, and the test timed out. That check changes the text size of the running app. No call stack was recorded, so the cause is not known: it can be the app or the system. A user could perhaps meet it by changing the text size while such a question is open; nobody has tried.

On iPhone `testDark` stood still twice on 26 December 2026 for 40 minutes, until its time limit, both times in Apple's contrast check at the same place: the lower part of the Words tab, in dark. Samples show the app idle, with its main thread waiting for input, so the test tool stood still and not the app. Why there is not known. The same check passed on `0c36cfc`.

In the next run on iPad the same check passed, so this happens only now and then. On iPhone `testDark` passed in the next run too.

Also open, on iPad: in run 51916409088 one tap on the first answer of the Level test was lost. The video shows the answer dim for a moment, so the touch arrived, but it was not marked, and the question stayed open. The code has no rule that would ignore it. Perhaps the system cancelled the touch; that is not proven. The test did not try a second tap. It does not tap twice on purpose, because that would hide the fault.

### Results for 1.0.0

The app file of 1.0.0 is from `28899c1`. After it only a UI test and documents changed, so both runs test the same app.

| Device | `28899c1`, run 51903614716 | `c0d3cbb`, run 51916409088 |
|---|---|---|
| iPhone 17 Pro | 12 of 14: `testDark` of `AuditTests` stood still; `testEveryTest` failed by a fault of the test, which tapped "I don't know" while the button faded out, and is corrected since | **14 of 14** |
| iPad | 13 of 14: `testLargestText` of `AuditTests` timed out | 13 of 14: `testFirstStartToTheGaps`, the lost tap |

On iPad each test passed in one of the two runs. All 14 passed together on `5ab4a5b`.

## Accuracy of the Level test

1,000 simulated learners took each test: honest ones, careless ones who tap words they do not know, and learners whose knowledge does not follow the model.

| | Goal | Quick | In sentences | Complete | Deep |
|---|---|---|---|---|---|
| Words and questions, on average | | 96 | 64 | 88 | 162 |
| Median error, share of the dictionary | 3% or less | 1.9% | 2.2% | 2.2% | 1.7% |
| Median error of over-claimers | | 2.6% | 2.8% | 2.3% | 1.8% |
| Half of the 90% range | | 6.2% | 7.2% | 7.2% | 5.4% |
| The 90% range holds the truth | 85% or more | 92% | 92% | 93% | 94% |
| Assumed-known words that are not known | 5% or less | 1.7% | 1.7% | 2.0% | 1.9% |

Someone who gets everything right ends at 99% of all words or just under it, whatever they had answered before, and the app calls that level 100. One mistake gives 99 at most.

The test In sentences can only use words that have a short sentence, a little more than half of all families. In the simulation they are known as often as other words of the same difficulty. For real people that is not known, and neither is whether a sentence makes it easier to judge honestly.

The Quick test is as exact as the Complete one here because the simulated learners judge their own knowledge well. The Complete test does not depend on that. The dictionary is all 83,284 families.

Someone who taps nothing on the pages of sentences, not even the made-up words, is corrected by the questions. With 4, 12 and 26% of all families known, the test found 4.8, 12.1 and 27.6. The Quick test, which asks nothing, gave 38 each time.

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
| Sentences of the Level test In sentences, on 26 December, after the last filter | 108 | 4 (4%) | none: three explain their word ("One is \"yok\", which means..."), one is a scrap |

Three rounds of 108 sentences before that found the causes that the filters now keep out: headings, names, explanations, and made-up words with the ending of another part of speech.

Another 336 questions of twelve kinds were read on 24 December to find faults, which were then fixed. The faults were not counted, so there is no rate for them.

## Not tested

- Installing on a real iPhone.
- How the spoken words sound.
- Whether a reminder arrives.
- A live Merriam-Webster lookup. Their terms allow no automated queries, so tests use made-up replies in their documented format.
