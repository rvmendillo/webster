# Story 1.2: The word database

Status: ready-for-dev

Spec Kit feature: `specs/001-word-database/`. OpenSpec change: `add-word-database`.

## Story
As a learner, I want every word of the dictionary with its meanings, sentences and family, offline, so that I can study any of them anywhere.

## Acceptance Criteria
1. `data/build.py` makes the database from the sources in `data/sources.json`, each checked against its SHA-256.
2. Every word belongs to one set: Core, More or Old. Inflected forms are not words of their own; they lead to their headword. Spelling variants share one entry.
3. Every word has at least one meaning with a part of speech and a source.
4. Every word belongs to one family with one head. A derived word joins a family only when its meaning follows from its parts.
5. Sentences carry the position of the word in them, their source and, when known, the meaning they show.
6. Every word has a difficulty, a usefulness rank and a subject field.
7. Offensive and vulgar words are marked.
8. The compressed file is under 50 MB, and `data/verify.py` passes.
9. A hand-read sample of 100 families and 100 meanings has at most 5% errors, written down in `docs/testing.md`.
10. `docs/data-sources.md` credits every source with its licence.
