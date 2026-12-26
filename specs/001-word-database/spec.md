# Feature Specification: The word database

**Feature Branch**: `claude/gallant-pasteur-15sg66` | **Created**: 2026-12-23 | **Status**: In progress | **Stories**: 1.1, 1.2

**Input**: "i want to master all words in merriam webster dictionary but to minimize the words i need to study" and "you can add words from other popular dictionaries not found on merriam".

## User Scenarios & Testing

### User Story 1 - Every word is there (Priority: P1)
I look for any word I meet and find it with its meanings, offline.

**Independent Test**: search 1,000 words taken at random from each source list; each one is found or has a recorded reason for being left out.

1. **Given** no network, **When** I open *obdurate*, **Then** I see its meanings, part of speech, a sentence, its family and where the entry comes from.
2. **Given** I type *mice*, **When** I search, **Then** I get *mouse*.
3. **Given** I type *colour*, **When** I search, **Then** I get *color*, which names both spellings.

### User Story 2 - One family is one word to study (Priority: P1)
When I know *obdurate*, I do not want to study *obdurately* and *obdurateness*.

**Independent Test**: 100 random family pairs are read by eye; at most 5% are wrong.

1. **Given** the Core set, **When** its families are counted, **Then** there are far fewer families than words, and unrelated words such as *form* and *inform* are apart.

### User Story 3 - Material for every kind of test (Priority: P2)
Questions need sentences, wrong options, word parts, passages and made-up words.

**Independent Test**: `data/verify.py` checks that each sentence holds its word where it says, and that no wrong option is a synonym or a relative.

### Edge Cases
- A word that no open source defines is left out, and the reason is counted.
- A word whose definition contains the word itself ("a waterfall is water that falls") is marked, so that a test does not give the answer away.
- A word with no usable sentence has none. The app says so.
- Slurs and vulgar words stay in the dictionary, marked. They are never an option in a question.

## Requirements

### Functional Requirements
- **FR-001**: Each word MUST be in one set: Core (Open English WordNet, ENABLE, 12Dicts), More (YAWL, and Wiktionary words people really use) or Old (only in Webster's 1913).
- **FR-002**: Inflected forms and spelling variants MUST lead to their word and MUST NOT be words of their own.
- **FR-003**: Each word MUST have a meaning with a part of speech and a source, a difficulty, a frequency, a subject and a family.
- **FR-004**: A derived word MUST join a family only on evidence about its main meaning. Pairs found wrong by eye are kept apart by `data/apart.txt`.
- **FR-005**: Each sentence MUST carry the position of its word, its source, and the meaning it shows when a dictionary attached it to one.
- **FR-006**: Wrong options MUST be of the same part of speech and of near difficulty, and MUST NOT be able to be right.
- **FR-007**: Every source MUST be listed with its address, checksum, licence and credit. Data that may not be passed on MUST NOT be in the repository.
- **FR-008**: The build MUST be repeatable from the listed sources with one command.

### Key Entities
- **Word**: spelling, set, family head, frequency, difficulty, subject, marks, pronunciation, origin.
- **Meaning**: part of speech, definition, labels, source, group of near-identical meanings.
- **Sentence**: text, position of the word, inflected form, source, credit, wrong options for a gap.
- **Passage**: a paragraph with four to six gaps.
- **Word part**: a prefix, root or suffix with its meaning and its words.

## Success Criteria
- **SC-001**: The compressed file is under 50 MB.
- **SC-002**: `data/verify.py` and `data/test_lexicon.py` pass.
- **SC-003**: At most 5% faults in 100 families and 100 main meanings read by eye.
- **SC-004**: A word, an inflected form or the start of a word is found in under 50 ms on a phone.

## Assumptions
- Merriam-Webster's own list cannot be used or compared: its terms forbid copying and automated lookups. ENABLE's author states that its words of more than eight letters came from Merriam-Webster's Collegiate Dictionary, 10th edition, so Core is close to it. The app does not claim more than that.
- Phrases of several words are out of scope for 1.0.
