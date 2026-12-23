# Story 2.2: Families, assumed-known words and Quick Sort

Status: ready-for-dev

Spec Kit feature: `specs/002-level-and-gaps/`. OpenSpec change: `add-level-and-gaps`.

## Story
As a learner, I want known words taken off my list safely, so that I study only my gaps.

## Acceptance Criteria
1. The study list holds family heads only, unless the user chooses to study derived words too.
2. A word is assumed known only at 95% probability or more.
3. Each study session tests some assumed words. When more of them fail than the threshold allows, the threshold rises by itself, and words below it return to the list.
4. Quick Sort shows one word at a time to mark "Know it" or "Don't know". A word marked known is off the list but is checked later. Undo brings back the last word.
5. Today shows the funnel: the whole dictionary, the families, and the gaps.
6. In the same 1,000 simulations, at most 5% of the assumed words are wrong.
