# Story 2.1: The level model and the level tests

Status: ready-for-dev

Spec Kit feature: `specs/002-level-and-gaps/`. OpenSpec change: `add-level-and-gaps`.

## Story
As a learner, I want a short test that tells me how many words I know, with its margin of error, so that I start from the truth.

## Acceptance Criteria
1. The Level test asks at most 60 questions and stops earlier when the range is narrow enough.
2. It mixes real words with made-up words, and checks some "I know it" answers with a meaning question.
3. The result says how many words of the chosen sets are known, with a 90% range.
4. The Dictionary Audit takes 50 random words from the whole dictionary and gives the score with its margin of error.
5. The Field test takes 20 words from one subject field and sets the level for that field.
6. On 1,000 simulated learners the median error is 3% of the dictionary or less, and the 90% range holds the truth at least 85% of the time. The learners include some who claim words they do not know, and some whose knowledge does not follow the model.
