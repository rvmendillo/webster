---
title: 'Twelve question types'
type: feature
ticket: '3-2-twelve-question-types'
created: '2026-12-23'
status: built
route: full
route_source: auto
review: ''
context: ['{project-root}/docs/stories/3-2-twelve-question-types.md', '{project-root}/.specify/memory/constitution.md']
warnings: []
deferred: []
---

## Intent

**Problem:** A question is worthless when two options fit or the text gives the answer away.

**Approach:** Twelve kinds made from the database. Pieces of the word are hidden, relatives and synonyms never are wrong options, spellings that differ by a capital never meet.

## Code Map

- `Quiz/QuestionMaker.swift`
- `Quiz/Masker.swift` -- what gives a word away

## Tasks & Acceptance

- [x] Word tests: Meaning, Reverse, Synonym, Opposite, Odd one out, Word parts, Recall, Dictation.
- [x] Context tests: Fill the gap, Which meaning, Right use, Passage.
- [x] Every question has exactly one right answer. Options are distinct, and no wrong option is a synonym of the right one.
- [x] The question does not give its answer away: a meaning never holds the word or a member of its family.
- [x] Recall and Dictation accept every correct spelling of the word, ignore case, and say "almost" for one wrong letter without marking it right.
- [x] After an answer, the learner sees the right answer and the word's meaning.
- [x] When a word has no material for a type, that type is not offered for it, and the word page says so for context tests.
- [x] A property test makes 5,000 questions of each type and checks points 3 and 4. Forty of each type are read by eye, with at most 5% faulty.

## Verification

`QuestionTests`: 5,000 words per kind.
