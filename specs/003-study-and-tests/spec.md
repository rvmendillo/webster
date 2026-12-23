# Feature Specification: Study and tests

**Feature Branch**: `claude/gallant-pasteur-15sg66` | **Created**: 2026-12-23 | **Status**: In progress | **Stories**: 3.1, 3.2

**Input**: "i want to master all words ... add various tests to know my level of knowledge, my comprehension of the context, and more". Mastery: "all but use meaning only by default". AI marking: "Leave it out".

## User Scenarios & Testing

### User Story 1 - Learn a gap and keep it (Priority: P1)
A word I do not know is taught, comes back just before I forget it, and is called mastered only when that is proved.

**Independent Test**: with a made-up clock, one word is followed from its first question to mastery.

1. **Given** a new word, **When** I answer two questions of different types right, **Then** it is known and I never get a lesson for it.
2. **Given** a new word, **When** I answer its check wrong, **Then** I see its lesson, meet it again later in the session, and it returns the next day.
3. **Given** I passed a word on 1 March, **When** I am right again on 22 March or later with no mistake between, **Then** it is mastered.
4. **Given** I change the bar from *Meaning* to *Everything*, **When** I look at my count, **Then** it follows the new bar at once, from the answers I already gave.

### User Story 2 - Be tested in many ways (Priority: P1)
Twelve kinds of questions test meaning, use in context, word parts, spelling and sound.

**Independent Test**: 5,000 questions of each kind are made and checked by rules; 40 of each are read by eye.

1. **Given** any question, **When** I look at it, **Then** exactly one answer is right and the question does not give it away.
2. **Given** a wrong answer, **When** it is marked, **Then** I see the right one and what the word means.
3. **Given** Recall, **When** I type *colour* for *color*, **Then** it is right; **When** I type *colr*, **Then** the app says "almost" and does not count it as right.
4. **Given** a passage with five gaps, **When** I place words from the list, **Then** each gap is marked on its own.

### User Story 3 - A plan for today and an honest finish date (Priority: P2)
1. **Given** 15 minutes a day, **When** I open the app, **Then** the plan fits about 15 minutes: reviews first, then new words, then a few checks of assumed words.
2. **Given** my pace, **When** I open Progress, **Then** I see a range of finish dates, and what more minutes a day would change.
3. **Given** a session I leave half way, **When** I open the app again, **Then** it goes on at the same question.

### Edge Cases
- Many days missed: the most endangered reviews come first, and new words wait. Nothing is lost and nothing is counted twice.
- The clock goes backwards (time zone, wrong date): intervals are never negative.
- A word with no opposite, no sentence or no word parts is not offered for that test.
- A definition that contains the word: the word is masked, or another kind of question is used.
- A synonym typed in Recall is not wrong: the app asks for another word.
- A word leaves the database in a later version: its answers stay in the file and are ignored.

## Requirements

### Functional Requirements
- **FR-001**: The scheduler MUST be FSRS-6 with its published default parameters, a target retention of 90% (settable from 80% to 95%), and whole days between reviews.
- **FR-002**: Wrong MUST count as *Again*, right with a hint or after a slow answer as *Hard*, right as *Good*.
- **FR-003**: A new word MUST be checked before it is taught. All skills of the bar passed with at least two right answers of different types, and no lesson, make it known.
- **FR-004**: The bars MUST be: *Meaning* (one of Meaning, Reverse, Synonym, Opposite, Odd one out); *Meaning + context* (adds one of Fill the gap, Which meaning, Right use, Passage); *Everything* (adds Recall and Dictation).
- **FR-005**: A skill is held when a right answer comes 21 days or more after the first right answer since the last mistake. A word is mastered when every skill of the bar is held.
- **FR-006**: A word with no material for a skill MUST be excused from it, and the app MUST say so on the word page.
- **FR-007**: Each question MUST have exactly one right answer, options that differ, no option that is a synonym or relative of the right one, and no sight of the answer in the prompt.
- **FR-008**: "I don't know" MUST be possible in every question, and counts as wrong without a penalty.
- **FR-009**: Every answer MUST be saved at once and never changed afterwards.
- **FR-010**: Progress MUST be exportable to one file and restorable from it. A damaged or foreign file MUST be refused without touching what is there.
- **FR-011**: The forecast MUST be a range, built from minutes a day, the user's own speed, the reviews to come, and the uncertainty of the level.

### Key Entities
- **Answer**: word, kind of question, right or not, hint, time taken, when, and whether the word had been taught.
- **Card**: stability, difficulty, last review, next review of one word.
- **Mark**: what the user said about a word (known, not known, skip).
- **Session**: the list of steps left, so that it can continue.

## Success Criteria
- **SC-001**: Stability, difficulty and due date equal `py-fsrs` 6.3.4 to 1e-9 on 500 generated histories.
- **SC-002**: 5,000 questions of each kind break no rule of FR-007.
- **SC-003**: At most 5% of 40 questions of each kind, read by eye, are faulty.
- **SC-004**: A question is ready in under 50 ms.

## Assumptions
- One schedule per word, not one per skill: each return of a word uses the skill of the bar that is least proven.
- Word parts is practice. It shows how a word is built, not that its meaning is known, so it does not count for mastery.
