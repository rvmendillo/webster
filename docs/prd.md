# Lacuna: PRD v1.0

A *lacuna* is a gap, a missing part. The app finds the gaps in your vocabulary and fills them.

## Goals
- Master every word of the English dictionary, letter by letter, with progress that can be trusted.
- Study as few words as possible: take away words already known, count a word family once, and start with the words met most often.
- Test in many ways: how big the vocabulary is, what a word means, how it is used in a sentence, how it is built, spelled and heard.
- Feel like one product with its own look, on iPhone and iPad.

## Users
- A learner who wants to master the whole Merriam-Webster dictionary and has a few minutes a day (primary).

## Words covered
- FR1 **Core set**: single words of modern English from open dictionaries (Open English WordNet, ENABLE, 12Dicts). It is on by default, as are the other two sets.
- FR2 **More set**: words of other popular dictionaries that are not in Core but are really used (from the word list YAWL and from Wiktionary). It can be turned on or off.
- FR3 **Old set**: words found only in Webster's Revised Unabridged Dictionary of 1913. It is off by default.
- FR4 Each word has a page: meanings by part of speech, sentences, synonyms and opposites, family, word parts, pronunciation (system voice), the 1913 entry when there is one, and the sources it was found in.
- FR5 With the user's own free API key, the word page shows the official Merriam-Webster Collegiate entry on request.
- FR6 Search by the start of a word, by any inflected form, and browse A to Z.

## Fewer words to study
- FR7 Word families: a derived word whose meaning follows from its parts is covered by the head of its family. The user can choose to study derived words too.
- FR8 Assumed known: a word is taken off the list when the level model gives at least 95% that it is known. It is marked as assumed, and each session tests some of these. When too many fail, the threshold rises by itself. With the setting *Check every word* nothing is assumed, and "I know it" proves nothing.
- FR9 Check before teaching: a new word starts with questions. Two right answers of different types take it off the list with no lesson.
- FR10 The rest, the gaps, are studied with the most useful words first. Words can also be skipped.

## Tests
- FR11 My level: Level test, Quick Sort, Dictionary Audit, Field test.
- FR12 Words: Meaning, Reverse, Synonym, Opposite, Odd one out, Word parts, Recall, Dictation.
- FR13 Context: Fill the gap, Which meaning, Right use, Passage.
- FR14 Every test is marked exactly by the app. After each answer the app shows what was right and why.
- FR15 Results are kept: score by test type, by field and over time.
- FR25 The Level test has four lengths. **Complete**, the default: two pages of words to find where to begin, then up to 70 real questions, one at a time, half about a word alone and half about a sentence; each answer decides how hard the next word is, and the level so far is on the screen; about 10 minutes. **Deep**: the same with up to 150 questions; about 25 minutes. **Quick**: eight pages of twelve words, on which the user only taps the words they know; about 2 minutes. All meet NFR3. **In sentences**: nine pages of six short real sentences with one marked word each, one of them made up, on which the user taps the words they do not know, and then ten questions about words they said they know; about 5 to 6 minutes. A Quick test and one in sentences can go on with questions. Any family of the dictionary can come up, and those never asked come first.
- FR27 To play with: Pairs, a game against the clock that does not count for the level; cards to throw in Quick Sort; a word of the day.
- FR26 The level goes from 0 to 100 and counts every family of every set, whatever sets are studied. 100 means every word: a Complete or Deep test without one mistake, which climbs to the hardest words there are, or proof of every family.
- FR26 **How this compares**: the level next to the levels of the Common European Framework, to national exams and school systems of several countries, and to native speakers. Every number has a published source. The app says that this is about vocabulary only.

## Study
- FR16 Spaced repetition (FSRS-6) chooses when each word returns.
- FR17 Three bars for *mastered*: Meaning (the default), Meaning + context, Everything. Each needs its skills passed, and passed again 21 days or more after the first pass.
- FR18 A daily plan sized in minutes: reviews first, then new words, then checks of assumed words.
- FR19 A forecast of the finish date, shown as a range, from the user's own pace.
- FR20 A daily reminder at a time the user picks.

## App
- FR21 Today, Tests, Words and Progress tabs, and Settings.
- FR22 Onboarding that ends with a level estimate and the user's own list of gaps.
- FR23 Backup to one file, restore from it, and an optional automatic copy to a folder the user picks.
- FR24 Brand: name, logo, icons (light, dark, tinted), colours, type and the gap motif.

## Non-functional requirements
- NFR1 Merriam-Webster's API terms are met (constitution I).
- NFR2 Correctness: 100% of the lines of `LacunaKit` covered; the scheduler equals `py-fsrs`; every generated question has exactly one right answer.
- NFR3 Honest estimates: on 1,000 simulated learners, for every length of the Level test, a median error of 3% of the dictionary or less, a 90% range that holds the truth at least 85% of the time, and at most 5% of the assumed words wrong.
- NFR4 Offline, iPhone and iPad, portrait and landscape, light and dark, largest text sizes, VoiceOver.
- NFR5 Fast: search results within 50 ms; the first screen within 2 seconds on a simulator.
- NFR6 Resilient: progress is saved after every answer; a session continues after the app is closed.
- NFR7 Private and safe: no analytics, no account, no third-party code; OWASP mapping in [security](security.md).

## Out of scope for 1.0
- Multi-word phrases and idioms, proper names of people and places.
- Free-text answers marked by AI (the owner chose to leave this out).
- Widgets and iCloud sync, which need a paid Apple developer account.
- The official Merriam-Webster word list, which their terms do not let an app copy.
