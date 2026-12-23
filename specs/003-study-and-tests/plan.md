# Implementation Plan: Study and tests

**Branch**: `claude/gallant-pasteur-15sg66` | **Date**: 2026-12-23 | **Spec**: [spec.md](./spec.md)

## Summary
Pure Swift in `ios/LacunaKit`: a scheduler, rules for mastery worked out from the kept answers, a planner, a session that can stop at any point, twelve question makers with their marking, and a small SQLite file for progress.

## Technical Context
- **Language**: Swift 6, folders `Study/`, `Quiz/`, `Progress/`; system SQLite only
- **Storage**: `Application Support/progress.sqlite`, complete file protection; the clock and all randomness are passed in
- **Testing**: XCTest on Linux and macOS; `py-fsrs` 6.3.4 histories as a fixture; property tests on the real word database

## Constitution Check
- **I (Merriam-Webster's terms)**: questions come only from open data; nothing from their site or API is used in a test. PASS
- **II (tested, content too)**: 100% of lines, 5,000 questions of each kind by rule, 40 by eye. PASS
- **III (honest numbers)**: mastery needs proof after 21 days; "almost" is not right; the forecast is a range. PASS
- **IV (offline, accessible)**: all local; every question can be answered with buttons or the keyboard, none by drag alone. Dictation also shows the definition. PASS
- **V (OWASP)**: progress is protected on the device; a restored file is checked for format, version and integrity before it replaces anything; all SQL uses bound values. PASS
- **VI (open data)**: every sentence shown names its source. Offensive words appear in tests only if the user allows them, and never as wrong options. PASS

## Design

### Study
- `FSRS`: FSRS-6 with no learning steps (the session itself repeats a missed word). Interval in whole days, 1 to 36,500.
- `Mastery`: from the answers of one word to its state: unseen, checking, known, learning, mastered; plus marks from the user (known, skipped) and the level model (assumed).
- `Planner`: given minutes, due cards, gaps and speed, makes today's list. Reviews with the lowest chance of recall come first. Reviews that do not fit wait for the next day.
- `Session`: steps *check*, *lesson*, *retest*, *review*, *assumed check*. A missed word returns after at least three other questions. Its state is saved after each answer.
- `Forecast`: goes through the days one by one: expected reviews from earlier words, then new words with the time left. Run with the low, middle and high values of what is uncertain.

### The twelve kinds of question

| Kind | Question | Wrong options |
|---|---|---|
| Meaning | the word; four definitions | main definitions of unrelated words, near in difficulty |
| Reverse | a definition; four words | the same words |
| Synonym | the word; four words | unrelated words of the same part of speech |
| Opposite | the word; four words | the same, and one synonym as a trap when there is one |
| Odd one out | four words, three share a meaning | the odd one is right |
| Word parts | what does *dur* mean in *obdurate*? | meanings of other parts of the same kind |
| Recall | a definition and the first letter; type the word | – |
| Dictation | hear the word, read its definition; type it | – |
| Fill the gap | a sentence with a gap; four words | words that fit the grammar but not the sense, checked when the database is built |
| Which meaning | a sentence; the meanings of the word | its other meanings that are not near-identical |
| Right use | the word; three or four sentences | sentences of other words, with this word put in |
| Passage | a paragraph with four to six gaps; a list of words | the other answers and two extra words |

A definition that names its own word (one in five) hides that word when it is asked. The wrong options then have a hidden word too, or are spelled with the same piece, so that it helps nobody. When too little is left, another kind is chosen, and in the end Recall with only the word itself hidden.

**Marking typed answers**: upper and lower case, accents, spaces and hyphens do not matter. Every recorded spelling is right. One wrong, missing, extra or swapped letter in a word of five letters or more gives "almost": one more try, counted as *Hard* when it is then right.

### Progress
Tables: `answer` (append-only), `card`, `mark`, `result`, `estimate`, `setting`, `session`. Words are stored by spelling. A `.lacuna` backup is the same database file, checked and migrated on restore.
