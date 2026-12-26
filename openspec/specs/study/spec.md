# study Specification

## Purpose

The daily plan, sessions, the schedule of reviews, mastery, the forecast, and how progress is kept.

## Requirements

### Requirement: Check before teaching
A new word SHALL be checked before it is taught. Right answers for every skill of the bar, at least two of them of different kinds, with no lesson, SHALL make it known.

#### Scenario: Already known
- **WHEN** the first two checks of different kinds are right
- **THEN** the word SHALL be known, with no lesson

#### Scenario: A gap
- **WHEN** a check is wrong
- **THEN** the lesson SHALL be shown, and the word SHALL be asked again later in the same session

### Requirement: Return before forgetting
The app SHALL schedule each taught word with FSRS-6 and its default parameters. The results SHALL equal `py-fsrs` 6.3.4 to 1e-9.

#### Scenario: Equal results
- **WHEN** 500 generated histories are replayed
- **THEN** stability, difficulty and due date SHALL equal those of `py-fsrs`

### Requirement: Mastery that lasts
A skill SHALL be held when a right answer comes 21 days or more after the first right answer since the last mistake. A word SHALL be mastered when every skill of the chosen bar is held. The bars SHALL be Meaning (the default), Meaning + context, and Everything.

#### Scenario: Mastered
- **WHEN** a word is right on day 0 and right again on day 21 with no mistake between
- **THEN** it SHALL be mastered at the bar *Meaning*

#### Scenario: A mistake between
- **WHEN** a mistake is made on day 10
- **THEN** the 21 days SHALL start again at the next right answer

#### Scenario: Another bar
- **WHEN** the bar is changed
- **THEN** the count SHALL change at once, from the kept answers

#### Scenario: No material
- **WHEN** a word has no usable sentence and the bar asks for context
- **THEN** the word SHALL be excused from context, and its page SHALL say so

### Requirement: A plan in minutes
The daily plan SHALL fit the chosen minutes: reviews first, then new words, then checks of assumed words.

#### Scenario: Many reviews
- **WHEN** more reviews are due than fit
- **THEN** those most likely to be forgotten SHALL come first, and new words SHALL wait

### Requirement: A forecast as a range
The finish date SHALL be shown as a range that reflects the pace, the reviews to come and the uncertainty of the level.

#### Scenario: Little data
- **WHEN** the app has been used for less than a week
- **THEN** the forecast SHALL use the minutes chosen and SHALL say that it will settle

### Requirement: Nothing is lost
Every answer SHALL be saved at once and never changed. A session SHALL continue after the app is closed.

#### Scenario: Closed in the middle
- **WHEN** the app is closed after seven of twenty questions and opened again
- **THEN** the session SHALL go on at the eighth

### Requirement: Backup and restore
Progress SHALL be saved to one `.lacuna` file and restored from it. A damaged or foreign file SHALL be refused, and the current progress SHALL stay as it was.

#### Scenario: A damaged file
- **WHEN** a file with missing bytes is restored
- **THEN** it SHALL be refused with a message, and nothing SHALL change

#### Scenario: A good file
- **WHEN** the user says yes to replacing the progress
- **THEN** the progress of the file SHALL be there, and every screen SHALL show its numbers without a new start

### Requirement: Chosen words in an open session
Words that the user chooses to study while a session is open SHALL come first, and the rest of the session SHALL follow. An answer SHALL count only for the word it was given to.

#### Scenario: Study it now
- **WHEN** a session is open and the user chooses "Study it now" on the page of a word
- **THEN** that word SHALL be the next step, and every other step SHALL stay in the session
