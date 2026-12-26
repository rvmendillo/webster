# Add the level model and the list of gaps

Stories: `docs/stories/2-1-level-model-and-tests.md`, `docs/stories/2-2-families-assumed-quick-sort.md`. Feature: `specs/002-level-and-gaps/`. User requests: "minimize the words i need to study, add various tests to know my level of knowledge"; "if you can add an option to simplify the test but can still accurately and precisely evaluate my current skill level thats better"; "maybe you can cross reference with national standardized tests across countries"; "i want a more comprehensive and realistic test that really is on my level. also make the test interactive. and all words should be covered in the tests".

## Why
Nobody should study words they already know. A test can estimate which those are, if it is honest about how sure it is.

## What Changes
- A level model that gives each word a chance of being known, from few answers.
- Four tests: Level test, Quick Sort, Dictionary Audit, Field test. The Level test asks real questions that follow the answers (Complete or Deep), or has nothing to do but tap the words one knows (Quick).
- A level from 0 to 100 over every family of the dictionary. 100 means every word: a Complete or Deep test without one mistake, which climbs to the hardest words there are, or proof of every family.
- The level is compared with the Common European Framework, with exams of several countries and with native speakers, from published numbers.
- Words at 95% or more are assumed known and are checked in every session. The threshold rises when checks fail.
- The list of gaps: family heads, most useful first, and the funnel from all words to what is left.

## Constitution check
- II: accuracy is proved by a simulation that runs as a test. III: every estimate has a range. IV: works offline. VI: no offensive words in tests unless allowed.

## Impact
- New: `ios/LacunaKit/Sources/LacunaKit/Level/`. The planner and the screens use it.
