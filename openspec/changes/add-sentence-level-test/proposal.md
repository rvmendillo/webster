# Add a Level test with words in sentences

Story: `docs/stories/2-1-level-model-and-tests.md`. Feature: `specs/002-level-and-gaps/`. User request: "is there easier and less time consuming to test overall level such as using the words directly in the sentence".

## Why
The Complete test takes about 10 minutes. The Quick test takes about 2, but shows bare words and trusts what is said. A word in a real sentence is easier to judge, and a few questions show whether the judgement was right.

## What Changes
- A fourth Level test, "In sentences": pages of short real sentences with one marked word each. The user taps the words they do not know.
- One word on each page is made up.
- After the pages, ten questions about words that were said to be known.
- Complete, Deep and Quick stay as they are, and Complete stays the default.

## Constitution check
- II: tests with the code, sentences read by eye with the rate in `docs/testing.md`. III: a range as in the other tests, the same limits in the simulation, and no level 100 from this test. IV: works offline, in both orientations, with large text and VoiceOver; a tapped word is not marked by colour alone. VI: each sentence with its credit, and the page says that made-up words stand in some.

## Impact
- `LevelTest`, `LevelTestModel`, `QuestionMaker`, `Learner`, the screen of the Level test. The word database and the progress file do not change.
