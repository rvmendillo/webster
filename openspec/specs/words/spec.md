# words Specification

## Purpose

The Words tab: every word with its state, search, the page of a word, and the official Merriam-Webster entry with the user's own key.

## Requirements

### Requirement: Any word, at once
The Words tab SHALL list all words from A to Z with their state and SHALL find words by their start and by inflected forms within 50 ms.

#### Scenario: An inflected form
- **WHEN** *ran* is typed
- **THEN** *run* SHALL be found

### Requirement: A page for each word
A word page SHALL show meanings, sentences, synonyms and opposites, family, word parts, sound, the 1913 entry, the user's state, and the source of each part.

#### Scenario: Sources
- **WHEN** a sentence is shown
- **THEN** its source SHALL be shown with it

### Requirement: The official entry on request
With the user's own key, the word page SHALL fetch the Merriam-Webster Collegiate entry when the user taps the button: one tap, one request. The entry SHALL be shown with their logo and name and SHALL be kept in memory only.

#### Scenario: Looked up
- **WHEN** the user taps *Look up in Merriam-Webster*
- **THEN** one request SHALL be made and the entry SHALL appear with their logo

#### Scenario: The app is closed
- **WHEN** the app is closed and opened again
- **THEN** nothing of the entry SHALL be stored on the device

#### Scenario: Daily limit
- **WHEN** 1,000 requests were made that day
- **THEN** the app SHALL NOT send another and SHALL say when it can

#### Scenario: Something is wrong
- **WHEN** the key is refused, the word is unknown or there is no network
- **THEN** the app SHALL say which, and SHALL list the suggestions Merriam-Webster sent for an unknown word

### Requirement: The key stays on the device
The key SHALL be stored in the Keychain for this device only, SHALL NOT be in backups or logs, and SHALL be removable.

#### Scenario: Backup
- **WHEN** a backup is made
- **THEN** the key SHALL NOT be in it

### Requirement: Independence
The app SHALL say that it is independent of Merriam-Webster and does not hold their official word list.

#### Scenario: About
- **WHEN** *Sources and licences* is opened
- **THEN** the notice SHALL be shown
