# Story 2.1: The level model and the level tests

Status: ready-for-dev

Spec Kit feature: `specs/002-level-and-gaps/`. OpenSpec change: `add-level-and-gaps`.

## Story
As a learner, I want a short test that tells me how many words I know, with its margin of error, so that I start from the truth.

## Acceptance Criteria
1. The Level test has two lengths. Short: eight pages of twelve words, on which the learner only taps the words they know. Full: the same, then 20 questions about the meaning of tapped words. A Short test can go on and become a Full one.
2. Two words on each page are made up. Tapping them lowers the result, and the result says so.
3. The result says how many words of the chosen sets are known, with a 90% range.
4. The Dictionary Audit takes 50 random words from the whole dictionary and gives the score with its margin of error.
5. The Field test takes 20 words from one subject field and sets the level for that field.
6. On 1,000 simulated learners, for both lengths, the median error is 3% of the dictionary or less, and the 90% range holds the truth at least 85% of the time. The learners include some who claim words they do not know, and some whose knowledge does not follow the model.
7. The result is compared with the levels of the Common European Framework, with exams or school systems of at least eight countries, and with native speakers aged 20 and 60. Every number has a published source, and the screen says that the comparison is about vocabulary only.
