---
title: 'Words, the word page and Merriam-Webster'
type: feature
ticket: '4-4-words-and-merriam-webster'
created: '2026-12-23'
status: in-progress
route: full
route_source: auto
review: ''
context: ['{project-root}/docs/stories/4-4-words-and-merriam-webster.md', '{project-root}/.specify/memory/constitution.md']
warnings: []
deferred: []
---

## Intent

**Problem:** The user wants the official entry too, within Merriam-Webster's terms.

**Approach:** A list with search in any form; one request per tap with the user's own key, memory only, their logo, a notice of independence.

## Code Map

- `ios/Lacuna/Screens/WordsView.swift`, `WordPageView.swift`, `WordView.swift`
- `MerriamWebster/`

## Tasks & Acceptance

- [ ] The Words tab lists every word from A to Z with its state, jumps by letter, and filters by state and set.
- [ ] Search finds words by their start and by inflected forms ("ran" finds "run").
- [ ] The word page shows everything in FR4 and where each part comes from.
- [ ] With a key, the page offers "Look up in Merriam-Webster". One tap makes one request. The entry shows their logo and name. Nothing is saved.
- [ ] Without a key, the page offers a link to the word on merriam-webster.com, and Settings explains how to get a key.
- [ ] A wrong key, an unknown word (with their suggestions), no network and the daily limit each have their own message.
- [ ] The app says it is independent of Merriam-Webster.

## Verification

`MerriamWebsterTests`, `FlowTests.testSearchAndTheOfficialEntry`.
