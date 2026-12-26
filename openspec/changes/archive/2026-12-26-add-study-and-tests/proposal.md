# Add study and the twelve kinds of question

Stories: `docs/stories/3-1-scheduler-mastery-plan.md`, `docs/stories/3-2-twelve-question-types.md`. Feature: `specs/003-study-and-tests/`. User request: "master all words ... my comprehension of the context, and more"; mastery "use meaning only by default"; AI marking "leave it out".

## Why
Knowing a word means more than picking its definition once. It must be tested in several ways and still be right weeks later.

## What Changes
- FSRS-6 scheduling, checks before lessons, three bars for mastery, a daily plan in minutes, a forecast as a range.
- Twelve kinds of question for meaning, context, parts, spelling and sound, all marked exactly by the app.
- A progress file that keeps every answer, with backup and restore.

## Constitution check
- I: questions use open data only. II: 5,000 questions of each kind by rule and 40 by eye. III: mastery is proved after 21 days; the forecast is a range. V: a restored file is checked first. VI: sentences name their source.

## Impact
- New: `Database/`, `Lexicon/`, `Study/`, `Quiz/`, `Progress/` in `ios/LacunaKit`.
