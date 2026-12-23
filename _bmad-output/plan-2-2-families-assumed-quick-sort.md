---
title: 'Families, assumed-known words and Quick Sort'
type: feature
ticket: '2-2-families-assumed-quick-sort'
created: '2026-12-23'
status: built
route: full
route_source: auto
review: ''
context: ['{project-root}/docs/stories/2-2-families-assumed-quick-sort.md', '{project-root}/.specify/memory/constitution.md']
warnings: []
deferred: []
---

## Intent

**Problem:** Even known words would be studied one by one.

**Approach:** Families count as one word; words at 95% or more are assumed known, checked in every session, with a threshold that rises by itself; Quick Sort by hand.

## Code Map

- `data/lexicon/families.py` -- families
- `Level/Gaps.swift` -- threshold and funnel
- `Models/QuickSortModel.swift` -- sorting with undo

## Tasks & Acceptance

- [x] The study list holds family heads only, unless the user chooses to study derived words too.
- [x] A word is assumed known only at 95% probability or more.
- [x] Each study session tests some assumed words. When more of them fail than the threshold allows, the threshold rises by itself, and words below it return to the list.
- [x] Quick Sort shows one word at a time to mark "Know it" or "Don't know". A word marked known is off the list but is checked later. Undo brings back the last word.
- [x] Today shows the funnel: the whole dictionary, the families, and the gaps.
- [x] In the same 1,000 simulations, at most 5% of the assumed words are wrong.

## Verification

`LearnerTests`, `SortingModelTests`.
