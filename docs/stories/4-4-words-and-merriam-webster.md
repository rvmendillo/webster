# Story 4.4: Words, the word page and Merriam-Webster

Status: ready-for-dev

Spec Kit feature: `specs/004-ios-app/`. OpenSpec change: `add-ios-app`.

## Story
As a learner, I want to look up any word, and see the official entry when I add my key.

## Acceptance Criteria
1. The Words tab lists every word from A to Z with its state, jumps by letter, and filters by state and set.
2. Search finds words by their start and by inflected forms ("ran" finds "run").
3. The word page shows everything in FR4 and where each part comes from.
4. With a key, the page offers "Look up in Merriam-Webster". One tap makes one request. The entry shows their logo and name. Nothing is saved.
5. Without a key, the page offers a link to the word on merriam-webster.com, and Settings explains how to get a key.
6. A wrong key, an unknown word (with their suggestions), no network and the daily limit each have their own message.
7. The app says it is independent of Merriam-Webster.
