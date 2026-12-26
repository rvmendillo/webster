---
title: 'The word database'
type: feature
ticket: '1-2-word-database'
created: '2026-12-23'
status: built
route: full
route_source: auto
review: ''
context: ['{project-root}/docs/stories/1-2-word-database.md', '{project-root}/.specify/memory/constitution.md']
warnings: []
deferred: []
---

## Intent

**Problem:** The official word list may not be copied, and open lists are full of names, forms, old spellings and side meanings.

**Approach:** Build one SQLite file from open sources in cached steps. Decide by evidence (capitals in books, tagged text, WordNet's shared meanings) and by hand where reading found faults: `data/apart.txt`, `data/same.txt`, `data/meanings.tsv`.

## Code Map

- `data/build.py` -- the steps
- `data/lexicon/` -- one module per question
- `data/verify.py` -- rules for the finished file

## Tasks & Acceptance

- [x] `data/build.py` makes the database from the sources in `data/sources.json`, each checked against its SHA-256.
- [x] Every word belongs to one set: Core, More or Old. Inflected forms are not words of their own; they lead to their headword. Spelling variants share one entry.
- [x] Every word has at least one meaning with a part of speech and a source.
- [x] Every word belongs to one family with one head. A derived word joins a family only when its meaning follows from its parts.
- [x] Sentences carry the position of the word in them, their source and, when known, the meaning they show.
- [x] Every word has a difficulty, a usefulness rank and a subject field.
- [x] Offensive and vulgar words are marked.
- [x] The compressed file is under 50 MB, and `data/verify.py` passes.
- [x] A hand-read sample of 100 families and 100 meanings has at most 5% errors, written down in `docs/testing.md`.
- [x] `docs/data-sources.md` credits every source with its licence.

## Verification

`python3 data/verify.py`, `uv run data/test_lexicon.py`, samples in `docs/testing.md`.
