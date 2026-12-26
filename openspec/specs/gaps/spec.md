# gaps Specification

## Purpose

Which words are left to study, which are assumed known, and how assumptions are checked.

## Requirements

### Requirement: Known words are assumed with care
A word SHALL be assumed known only when its chance is at or above the threshold, which starts at 95%. It SHALL be marked as assumed. In the simulation at most 5% of the assumed words SHALL be unknown.

#### Scenario: Assumed
- **WHEN** the chance of knowing a word is 97%
- **THEN** the word SHALL NOT be in the study list and SHALL be shown as assumed

### Requirement: The threshold corrects itself
Each session SHALL check a few assumed words. When the checks fail more often than the threshold allows, the threshold SHALL rise one step.

#### Scenario: Too many misses
- **WHEN** the misses among the checks are more than the threshold can explain
- **THEN** the threshold SHALL rise and the words below it SHALL return to the study list

### Requirement: One family, one word to study
The study list SHALL hold the heads of families only, most useful first, unless the user chooses to study derived words too.

#### Scenario: Derived words
- **WHEN** derived words are switched on
- **THEN** each derived word SHALL be an item of its own

### Requirement: Quick Sort
The user SHALL be able to sort words by hand into known and not known, with Undo. Words claimed as known SHALL be checked later.

#### Scenario: Undo
- **WHEN** the user taps Undo
- **THEN** the last word SHALL return with no mark

### Requirement: The funnel
The app SHALL show how the dictionary shrinks: all words, families, known, assumed, left to study. The numbers SHALL add up.

#### Scenario: Adding up
- **WHEN** the funnel is shown
- **THEN** known, assumed, in study, skipped and left SHALL add up to the families of the chosen sets
