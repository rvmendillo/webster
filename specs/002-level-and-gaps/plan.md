# Implementation Plan: Know my level, find my gaps

**Branch**: `claude/gallant-pasteur-15sg66` | **Date**: 2026-12-23 | **Spec**: [spec.md](./spec.md)

## Summary
A Bayesian level model on a small grid turns answers into a chance of knowing each word. The level tests choose words for it, and the study list is what remains when well-known words are taken off. The level is also set beside exams and native speakers.

## Technical Context
- **Language**: Swift 6, package `ios/LacunaKit`, folder `Level/`; no dependencies
- **Testing**: XCTest on Linux and macOS; a simulation of 1,000 learners runs as a test, on a fixed seed
- **Performance**: next page under 100 ms; the chance for all 57,000 families under 100 ms

## Constitution Check
- **I (Merriam-Webster's terms)**: not touched. PASS
- **II (tested)**: every line covered; the claims about accuracy are tests, not remarks. PASS
- **III (honest numbers)**: every estimate has a range; assumed words are labelled and checked; learners that do not fit the model are part of the proof. PASS
- **IV (offline, accessible)**: all on the device. The tests need no colour or gesture: every action has a button. PASS
- **V (OWASP)**: no network, no new data leaves the device. PASS
- **VI (open data)**: uses the difficulty and subject of the word database, and two open lists of words graded by the Common European Framework. Of exams, only published numbers are used, never their word lists. Offensive words are left out of the tests. PASS

## Design

**Chance of knowing a word.** `p = logistic(slope × (ability − difficulty) + offset of the subject)`. The unknowns are ability, slope and the rate of false claims. They are held as a probability on a grid, starting from a broad prior.

**What each answer says**

| Answer | If known | If not known |
|---|---|---|
| "I know it" | 0.98 | false-claim rate |
| "I don't know it" | 0.02 | 1 − false-claim rate |
| "I know it" to a made-up word | – | false-claim rate |
| Right in a question with four options | 0.97 | 0.25 to 0.35, by type |
| "I don't know" in such a question | 0.02 | 0.6 |

**Misfit.** Real people do not follow a curve exactly. Two safeguards widen the range: each answer counts a little less than the model says, and with many answers their total weight is capped.

**Pages.** A page holds ten real words and two made-up ones. For each real word an ability is drawn from what is known so far, each as often as it is likely, and a word of that difficulty is taken: there an answer says the most. The first page is therefore broad and the later ones narrow. Eight pages of twelve were chosen by trying ten shapes on 600 simulated learners each: fewer pages miss the target, more add little.

**Questions about meaning.** The Full test asks 20 of the tapped words, the hardest first. They mostly help people who tap too freely.

**The easy end of the scale.** Word difficulty comes from native speakers, and nearly all of them know every common word. For learners the common words are spread out by frequency, 2.4 steps of the scale for each step of frequency.

**Comparison.** Three published yardsticks are used, all for vocabulary only.

| Yardstick | How it is read | Source |
|---|---|---|
| Level of the framework | words known of the 5,000 most common: A2 from 1,500, B1 from 2,625, B2 from 3,250, C1 from 3,750, C2 from 4,500 | Milton and Alexiou, 2009 |
| Exams and school systems | the number of words the syllabus names (reached when 90% of as many of the most common words are known), or the official link to the framework | `data/exams.tsv`, one source for each row |
| Native speakers of 20 and 60 | the words that the lowest 5%, the middle and the highest 5% know, placed on our scale when the word database is built | Brysbaert, Stevens, Mandera and Keuleers, 2016 |

**Subjects.** Each of the 18 subjects has an offset with a prior centred on zero. Answers in the subject move it.

**Assumed words.** Chance at or above the threshold (0.95, then 0.97, then 0.99). Each session checks a few, chosen near the threshold. When the misses are more than the threshold allows (one-sided test at 90%), it goes up one step.

**Audit.** 50 words drawn evenly from the families of the chosen sets. Score = right minus a third of the wrong ones, with a 90% interval (Wilson).

**Files**: `Level/LevelModel.swift`, `LevelTest.swift` (with the Field test and the Audit), `Comparison.swift`, `WordPicker.swift`, `Gaps.swift`, `Models/LevelTestModel.swift`, `Models/QuickSortModel.swift`; tests `LevelTests`, `LevelSimulationTests`, `ComparisonTests`, `LearnerTests`.
