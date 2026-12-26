# app Specification

## Purpose

What the app shows and how it behaves: tabs, onboarding, Today, sessions, the tests, settings, backup and the brand.

## Requirements

### Requirement: One tap to the right thing
The app SHALL have the tabs Today, Tests, Words and Progress, with Settings behind the gear. Today SHALL have one main button that starts or continues the session.

#### Scenario: A session left open
- **WHEN** a session was left half way
- **THEN** the button SHALL say *Continue* and go on where it stopped

### Requirement: Onboarding ends with the gaps
Onboarding SHALL explain the idea, ask for minutes a day, offer the Level test and end with the number of gaps. It SHALL be possible to skip it.

#### Scenario: Skipped
- **WHEN** the Level test is skipped
- **THEN** the app SHALL work with a broad first estimate and offer the test on Today

### Requirement: Things to play with
The app SHALL offer Pairs, a game of six words and their meanings against the clock. It SHALL keep the fastest game, and its answers SHALL NOT change the level. It SHALL use words that are known or being learned, because a meaning that was seen would spoil a later check. Movement SHALL stop when the system asks for less motion.

#### Scenario: A game of Pairs
- **WHEN** a word and its own meaning are chosen
- **THEN** the pair SHALL be closed, and after the sixth pair the time SHALL be shown beside the fastest game

#### Scenario: A wrong pair
- **WHEN** a word and another meaning are chosen
- **THEN** both cards SHALL shake, the miss SHALL be counted, and the level SHALL stay as it is

### Requirement: Cards and a word of the day
Quick Sort SHALL let the user throw the word to either side, with buttons that do the same. Today SHALL show a word of the day, and its meaning only after the user said whether they know it. The word SHALL stay for the day, until it is studied or leaves the list.

#### Scenario: The word of the day
- **WHEN** the user says that they know the word, or that they do not
- **THEN** the answer SHALL be kept like a claim on the page of the word, and the meaning of that same word SHALL be shown, however far the answer moved the level

### Requirement: Sixteen tests
The Tests tab SHALL list 16 tests in three groups with what each measures, its length and the last result. A result SHALL list the missed words and offer to study them.

#### Scenario: Leaving early
- **WHEN** a test is left before its end
- **THEN** the app SHALL ask first and keep the answers given

### Requirement: A brand from one source
Mark, icons and colours SHALL be made from one set of vector shapes and one colour table. Text SHALL have a contrast of at least 4.5 to 1 in light and dark.

#### Scenario: Contrast
- **WHEN** the tests run
- **THEN** each pair of text and background colours SHALL be measured

### Requirement: Works for everyone, on both devices
Every screen SHALL work on iPhone and iPad, in portrait and landscape, with VoiceOver, with Reduce Motion and at the largest text size.

#### Scenario: Largest text
- **WHEN** the largest text size is set
- **THEN** no text SHALL be cut off and every action SHALL be reachable

### Requirement: Settings
Settings SHALL offer minutes a day, bar, word sets, derived words, offensive words, retention, reminder, key, backup, sources and erase. Erase SHALL ask twice.

#### Scenario: Reminder refused
- **WHEN** notifications are not allowed
- **THEN** the app SHALL say so and open the system settings on request
