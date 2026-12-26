# Add the word database

Story: `docs/stories/1-2-word-database.md`. Feature: `specs/001-word-database/`. User requests: "master all words in merriam webster dictionary" and "you can add words from other popular dictionaries not found on merriam".

## Why
The app needs every word with its meanings, family, difficulty and test material, offline. Merriam-Webster does not allow its text or word list to be copied, so the words come from open dictionaries.

## What Changes
- Python scripts that build one SQLite file from ten open sources, listed with licence and checksum in `data/sources.json`.
- Three sets of words: Core, More and Old.
- Word families, so that one word stands for all that follow from it.
- Sentences, passages, wrong options, word parts and made-up words for the tests.
- `data/lexicon.sqlite.xz`, a check of the finished file and tests of the build code.

## Constitution check
- I: no Merriam-Webster content or lookup. II: checks and samples read by eye. III: difficulty is a prediction, and its error is published. V: checksums. VI: every source credited, and norms that may not be passed on stay out.

## Impact
- New: `data/`, `docs/data-sources.md`. The app and its tests read the file. It adds about 45 MB to the repository.
