# word-database Specification

## Purpose

What the offline dictionary holds, where it comes from, and how it is built and checked.

## Requirements

### Requirement: Words from open dictionaries only
The word database SHALL be built only from sources whose licence allows it to be passed on, each listed with its address, checksum, licence and credit. It SHALL hold no text or list taken from Merriam-Webster's site or API.

#### Scenario: A source is added
- **WHEN** a source is used by the build and is not in `data/sources.json` with a licence and a credit
- **THEN** the check of the database SHALL fail

#### Scenario: Norms that may not be passed on
- **WHEN** the difficulty of words is fitted to published norms
- **THEN** only the fitted weights and their measured error SHALL be in the repository

### Requirement: Three sets
Each word SHALL be in one set: Core (Open English WordNet, ENABLE, 12Dicts), More (words of YAWL and Wiktionary that people really use) or Old (only in Webster's 1913).

#### Scenario: Counting to 100%
- **WHEN** the app counts how much of the dictionary is mastered
- **THEN** 100% SHALL be the families of all sets

### Requirement: Forms and spellings lead to one word
Inflected forms and spelling variants SHALL lead to their word and SHALL NOT be words of their own, unless a dictionary defines them on their own.

#### Scenario: An inflected form
- **WHEN** *mice* is looked up
- **THEN** *mouse* SHALL be found

#### Scenario: Two spellings
- **WHEN** *colour* is looked up
- **THEN** *color* SHALL be found, with both spellings

### Requirement: Families joined on meaning
A derived word SHALL join the family of its base only when its main meaning follows from the base. Pairs found wrong by eye SHALL be kept apart.

#### Scenario: A derived word
- **WHEN** families are built
- **THEN** *obdurately* SHALL be in the family of *obdurate*

#### Scenario: A false friend
- **WHEN** two words only look alike, such as *sewer* and *sew*
- **THEN** they SHALL be in different families

### Requirement: Material for tests that is right by rule
Each sentence SHALL hold its word at the recorded place. Each wrong option SHALL have the part of speech of the right one, and SHALL NOT be its synonym, its relative or an offensive word.

#### Scenario: The file is checked
- **WHEN** `data/verify.py` runs on the finished file
- **THEN** every sentence, option, passage and family SHALL meet these rules, or the check SHALL fail

### Requirement: Definitions that give the word away are marked
A word whose definition holds the word or a member of its family SHALL be marked, so that no test shows its own answer.

#### Scenario: A waterfall
- **WHEN** the definition of *waterfall* contains *fall*
- **THEN** the word SHALL carry that piece as a mark

### Requirement: A small file
The compressed database SHALL be under 50 MB and SHALL be made by one command.

#### Scenario: Size
- **WHEN** `data/lexicon.sqlite.xz` is committed
- **THEN** it SHALL be under 50 MB
