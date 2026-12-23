# Story 3.2: Twelve question types

Status: ready-for-dev

Spec Kit feature: `specs/003-study-and-tests/`. OpenSpec change: `add-study-and-tests`.

## Story
As a learner, I want to be tested on meaning, use, parts, spelling and sound, so that I really know a word.

## Acceptance Criteria
1. Word tests: Meaning, Reverse, Synonym, Opposite, Odd one out, Word parts, Recall, Dictation.
2. Context tests: Fill the gap, Which meaning, Right use, Passage.
3. Every question has exactly one right answer. Options are distinct, and no wrong option is a synonym of the right one.
4. The question does not give its answer away: a meaning never holds the word or a member of its family.
5. Recall and Dictation accept every correct spelling of the word, ignore case, and say "almost" for one wrong letter without marking it right.
6. After an answer, the learner sees the right answer and the word's meaning.
7. When a word has no material for a type, that type is not offered for it, and the word page says so for context tests.
8. A property test makes 5,000 questions of each type and checks points 3 and 4. Forty of each type are read by eye, with at most 5% faulty.
