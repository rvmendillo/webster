# Implementation Plan: Know my level, find my gaps

**Branch**: `claude/gallant-pasteur-15sg66` | **Date**: 2026-12-23 | **Spec**: [spec.md](./spec.md)

## Summary
A Bayesian level model on a small grid turns answers into a chance of knowing each word. The level tests choose questions for it, and the study list is what remains when well-known words are taken off.

## Technical Context
- **Language**: Swift 6, package `ios/LacunaKit`, folder `Level/`; no dependencies
- **Testing**: XCTest on Linux and macOS; a simulation of 1,000 learners runs as a test, on a fixed seed
- **Performance**: next question under 50 ms; the chance for all 57,000 families under 100 ms

## Constitution Check
- **I (Merriam-Webster's terms)**: not touched. PASS
- **II (tested)**: every line covered; the claims about accuracy are tests, not remarks. PASS
- **III (honest numbers)**: every estimate has a range; assumed words are labelled and checked; learners that do not fit the model are part of the proof. PASS
- **IV (offline, accessible)**: all on the device. The tests need no colour or gesture: every action has a button. PASS
- **V (OWASP)**: no network, no new data leaves the device. PASS
- **VI (open data)**: uses the difficulty and subject of the word database. Offensive words are left out of the tests. PASS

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

**Next question.** For each candidate (real words at spread difficulties, a made-up word, a check of the last claim) the expected remaining variance of the result is worked out; the smallest wins. At least six made-up words and three checks are asked unless the test ends early.

**Subjects.** Each of the 18 subjects has an offset with a prior centred on zero. Answers in the subject move it.

**Assumed words.** Chance at or above the threshold (0.95, then 0.97, then 0.99). Each session checks a few, chosen near the threshold. When the misses are more than the threshold allows (one-sided test at 90%), it goes up one step.

**Audit.** 50 words drawn evenly from the families of the chosen sets. Score = right minus a third of the wrong ones, with a 90% interval (Wilson).

**Files**: `Level/LevelModel.swift`, `LevelTest.swift`, `FieldTest.swift`, `Audit.swift`, `QuickSort.swift`, `Gaps.swift`; tests `LevelModelTests`, `LevelSimulationTests`, `GapsTests`.
