# Feature Specification: Know my level, find my gaps

**Feature Branch**: `claude/gallant-pasteur-15sg66` | **Created**: 2026-12-23 | **Status**: In progress | **Stories**: 2.1, 2.2

**Input**: "minimize the words i need to study, add various tests to know my level of knowledge".

## User Scenarios & Testing

### User Story 1 - A short test tells me how many words I know (Priority: P1)
I answer up to 60 quick questions and see how many word families I know, with a range.

**Independent Test**: 1,000 simulated learners take the test; their true counts are compared with the result.

1. **Given** a new user, **When** I finish the Level test, **Then** I see "about 31,400 of 57,186 word families, between 29,800 and 33,000" and what that leaves to study.
2. **Given** I claim to know a made-up word, **When** the test ends, **Then** my estimate is lower than if I had not, and the result says why.
3. **Given** my answers settle early, **When** the range is narrow enough, **Then** the test ends before 60 questions.

### User Story 2 - Known words leave my list safely (Priority: P1)
Words I almost certainly know are not in my way, but the app does not trust itself blindly.

**Independent Test**: in the same simulations, at most 5% of the words assumed known are not known.

1. **Given** my level, **When** the list is made, **Then** only words with a 95% chance or more are assumed known, and they are marked "assumed".
2. **Given** checks of assumed words fail more often than the threshold allows, **When** the next plan is made, **Then** the threshold rises, and words below it return to my list.

### User Story 3 - I sort words myself (Priority: P2)
1. **Given** Quick Sort shows a word, **When** I choose "I know it", **Then** it leaves the list and will be checked later.
2. **Given** a slip, **When** I tap Undo, **Then** the last word comes back.

### User Story 4 - I audit the whole dictionary or one subject (Priority: P2)
1. **Given** the Dictionary Audit, **When** I answer 50 random words, **Then** I see my score with its margin of error.
2. **Given** a Field test on *Food and drink*, **When** I answer 20 words, **Then** the level for that subject is adjusted, and so are its assumed words.

### Edge Cases
- Someone who knows nothing, or everything, gets a sensible range at the end of the scale.
- Someone who says "I know it" to everything gets a wide range and a note, not a high score.
- A test left half way can be continued or dropped. Its answers count either way.
- Words added later (another set switched on) use the same level.

## Requirements
- **FR-001**: The Level test MUST ask at most 60 questions, of three kinds: a real word (know it or not), a made-up word, and a check of the meaning of a word just claimed.
- **FR-002**: Each next question MUST be the one expected to narrow the result most, with a minimum number of made-up words and checks.
- **FR-003**: Results MUST be shown with a 90% range.
- **FR-004**: The level MUST also learn from the first answer to each word in any other test or session, before that word is taught.
- **FR-005**: The chance of knowing each word MUST take the subject into account when there are answers in it.
- **FR-006**: The threshold for assumed words MUST start at 95% and MUST rise when checks show more misses than it allows.
- **FR-007**: The study list MUST hold family heads only, unless derived words are switched on. It is ordered by usefulness.
- **FR-008**: Today MUST show the funnel: all words, families, known, assumed, left to study.

## Success Criteria
- **SC-001**: Over 1,000 simulated learners, the median error is 3% of the Core families or less.
- **SC-002**: The 90% range holds the truth for at least 85% of them.
- **SC-003**: At most 5% of assumed words are wrong.
- **SC-004**: Choosing the next question takes under 50 ms.

## Assumptions
- The simulated learners include careful ones, some who claim 10–40% of the words they do not know, specialists, people whose knowledge follows frequency only loosely, and errors in the word difficulties themselves.
