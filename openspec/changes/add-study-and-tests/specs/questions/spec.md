## ADDED Requirements

### Requirement: Twelve kinds of question
The app SHALL ask: Meaning, Reverse, Synonym, Opposite, Odd one out, Word parts, Recall, Dictation, Fill the gap, Which meaning, Right use and Passage.

#### Scenario: No material
- **WHEN** a word has no material for a kind
- **THEN** that kind SHALL NOT be offered for it

### Requirement: One right answer
Each question SHALL have exactly one right answer and options that differ. No wrong option SHALL be a synonym or a relative of the right one.

#### Scenario: Five thousand of each kind
- **WHEN** 5,000 questions of each kind are made from random words
- **THEN** none SHALL break this rule

### Requirement: No sight of the answer
A question SHALL NOT show its answer or a member of its family in the prompt, unless every option shares that piece.

#### Scenario: A definition with the word in it
- **WHEN** the definition of *waterfall* contains *fall*
- **THEN** *fall* SHALL be masked, or another kind of question SHALL be used

### Requirement: Typed answers are marked fairly
Recall and Dictation SHALL accept every recorded spelling and ignore case, accents, spaces and hyphens. One wrong letter SHALL give "almost" and another try, and SHALL NOT be right. A synonym SHALL give another try.

#### Scenario: Another spelling
- **WHEN** *colour* is typed for *color*
- **THEN** it SHALL be right

#### Scenario: One letter wrong
- **WHEN** *obdurete* is typed for *obdurate*
- **THEN** the app SHALL say "almost", and only a right second try SHALL count, as *Hard*

### Requirement: Learning from each answer
After an answer the app SHALL show the right answer and what the word means. "I don't know" SHALL always be possible.

#### Scenario: I don't know
- **WHEN** the user taps "I don't know"
- **THEN** the right answer SHALL be shown and the word SHALL count as not known
