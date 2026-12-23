# Add the level model and the list of gaps

Stories: `docs/stories/2-1-level-model-and-tests.md`, `docs/stories/2-2-families-assumed-quick-sort.md`. Feature: `specs/002-level-and-gaps/`. User request: "minimize the words i need to study, add various tests to know my level of knowledge".

## Why
Nobody should study words they already know. A short test can estimate which those are, if it is honest about how sure it is.

## What Changes
- A level model that gives each word a chance of being known, from few answers.
- Four tests: Level test, Quick Sort, Dictionary Audit, Field test.
- Words at 95% or more are assumed known and are checked in every session. The threshold rises when checks fail.
- The list of gaps: family heads, most useful first, and the funnel from all words to what is left.

## Constitution check
- II: accuracy is proved by a simulation that runs as a test. III: every estimate has a range. IV: works offline. VI: no offensive words in tests unless allowed.

## Impact
- New: `ios/LacunaKit/Sources/LacunaKit/Level/`. The planner and the screens use it.
