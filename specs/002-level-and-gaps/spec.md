# Feature Specification: Know my level, find my gaps

**Feature Branch**: `claude/gallant-pasteur-15sg66` | **Created**: 2026-12-23 | **Status**: In progress | **Stories**: 2.1, 2.2

**Input**: "minimize the words i need to study, add various tests to know my level of knowledge"; later "if you can add an option to simplify the test but can still accurately and precisely evaluate my current skill level thats better" and "maybe you can cross reference with national standardized tests across countries".

## User Scenarios & Testing

### User Story 1 - A test at my level tells me how many words I know (Priority: P1)
I answer real questions, one at a time. Each fits my answers so far, and I see my level move. At the end I see my level of all words from 0 to 100, with a range. When I have no time, I only tap the words I know.

**Independent Test**: 1,000 simulated learners take the test, in every length; their true counts are compared with the result.

1. **Given** a new user, **When** I finish the Complete test, **Then** I see my level, how many of all word families I know, the range, and what that leaves to study.
2. **Given** I tap a made-up word, **When** the test ends, **Then** my estimate is lower than if I had not, and the result says why.
3. **Given** I want it more exact, **When** I choose the Deep test, or go on after a Quick one, **Then** I am asked more questions.
5. **Given** I answer right, **When** the next question comes, **Then** it is about a harder word than after a wrong answer, on the whole.
6. **Given** every family was proven by right answers, **Then** my level is 100. **Given** I make no mistake in a Complete or Deep test, **Then** it is 100 too, until my first mistake.
4. **Given** I took a test before, **When** I take another, **Then** it starts near the level found before, measures anew, and asks other words. Its result is my level.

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

### User Story 5 - I see how I compare (Priority: P2)
A number of word families says little by itself. I want to see it next to exams and people I know of.

**Independent Test**: someone who knows only common words, someone in the middle of the native speakers and someone near the top each get a comparison that fits.

1. **Given** a level, **When** I open "How this compares", **Then** I see the level of the Common European Framework that learners with a vocabulary of my size have, and the share I know of the words of each level.
2. **Given** a country, **When** I look at its exam or school system, **Then** I see what it expects, whether my vocabulary reaches it, and where the number was published.
3. **Given** native speakers aged 20 and 60, **When** I look at them, **Then** I see how many of 100 know fewer words than I do, with a range.
4. **Given** any of this, **Then** the app says that it compares vocabulary only, not reading, listening, writing or speaking.

### Edge Cases
- Someone who knows nothing, or everything, gets a sensible range at the end of the scale.
- Someone who says "I know it" to everything gets a wide range and a note, not a high score.
- A test left half way is dropped, but its answers count, and the next test starts from them.
- An exam whose organisers publish neither a number of words nor a link to the framework is not listed.
- Words added later (another set switched on) use the same level.

## Requirements
- **FR-001**: The Complete Level test MUST show two pages of twelve words, two of them made up, and then ask up to 70 questions, half of them about a word in a sentence. The Deep test MUST do the same with up to 150. The Quick test MUST show eight pages and ask nothing but which words are known.
- **FR-002**: Each word MUST be as hard as the level is likely to be after the answers before. The level so far MUST be on the screen while questions are asked.
- **FR-011**: The level MUST go from 0 to 100 and count every family of every set. A Complete or Deep test without a mistake, or proof of every family by right answers, MUST give 100. Such a test MUST have asked words among the hardest of all.
- **FR-012**: Every family MUST be possible to ask, and tests MUST prefer words that were never asked.
- **FR-003**: Results MUST be shown with a 90% range.
- **FR-004**: The level MUST also learn from the first answer to each word in any other test or session, before that word is taught.
- **FR-005**: The chance of knowing each word MUST take the subject into account when there are answers in it.
- **FR-006**: The threshold for assumed words MUST start at 95% and MUST rise when checks show more misses than it allows. With *Check every word* (off by default) no word MUST be assumed known, and a claim MUST NOT count as proof.
- **FR-007**: The study list MUST hold family heads only, unless derived words are switched on. It is ordered by usefulness.
- **FR-008**: Today MUST show the funnel: all words, families, known, assumed, left to study.
- **FR-009**: The result MUST be compared with the levels of the Common European Framework, with exams or school systems of at least eight countries, and with native speakers. Each number MUST name its published source.
- **FR-010**: The comparison MUST say that it is about vocabulary only.

## Success Criteria
- **SC-001**: Over 1,000 simulated learners, the median error is 3% of all families or less, for every length.
- **SC-002**: The 90% range holds the truth for at least 85% of them.
- **SC-003**: At most 5% of assumed words are wrong.
- **SC-004**: Choosing the words of the next page takes under 100 ms.
- **SC-005**: The words of the open graded lists get harder, on average, at every step from A1 to C2.

## Assumptions
- The simulated learners include careful ones, some who claim 10–40% of the words they do not know, specialists, people whose knowledge follows frequency only loosely, and errors in the word difficulties themselves.
