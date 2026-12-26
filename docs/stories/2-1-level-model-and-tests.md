# Story 2.1: The level model and the level tests

Status: review

Spec Kit feature: `specs/002-level-and-gaps/`. OpenSpec change: `add-level-and-gaps`.

## Story
As a learner, I want a test at my own level that tells me how many words I know, with its margin of error, so that I start from the truth.

## Acceptance Criteria
1. The Level test has four lengths. Complete: two pages of words, then up to 70 questions that follow the answers, half of them in sentences, with the level so far on the screen. Deep: up to 150 questions. Quick: eight pages of twelve words, on which the learner only taps the words they know; it can go on with questions. In sentences: pages of real sentences with one marked word each, on which the learner taps the words they do not know, and then ten questions about words they said they know. The level goes from 0 to 100 over every family, 100 means every word: a Complete or Deep test without one mistake, which climbs to the hardest words there are, or proof of every family.
2. Two words on each page are made up. Tapping them lowers the result, and the result says so.
3. The result says how many words of the chosen sets are known, with a 90% range.
4. The Dictionary Audit takes 50 random words from the whole dictionary and gives the score with its margin of error.
5. The Field test takes 20 words from one subject field and sets the level for that field.
6. On 1,000 simulated learners, for every length, the median error is 3% of the dictionary or less, and the 90% range holds the truth at least 85% of the time. The learners include some who claim words they do not know, and some whose knowledge does not follow the model.
7. The result is compared with the levels of the Common European Framework, with exams or school systems of at least eight countries, and with native speakers aged 20 and 60. Every number has a published source, and the screen says that the comparison is about vocabulary only.
