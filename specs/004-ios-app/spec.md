# Feature Specification: The iOS app

**Feature Branch**: `claude/gallant-pasteur-15sg66` | **Created**: 2026-12-23 | **Status**: In progress | **Stories**: 4.1, 4.2, 4.3, 4.4, 4.5, 5.1, 5.2

**Input**: "create me a native ios with branding ... test thoroughly".

## User Scenarios & Testing

### User Story 1 - Open and start (Priority: P1)
I open the app and one button starts the right thing.

**Independent Test**: a UI test goes from the first launch to the end of the first session.

1. **Given** a new install, **When** I go through onboarding, **Then** I choose my minutes a day, take the Level test, and see my gaps.
2. **Given** a day with a plan, **When** I tap *Start*, **Then** the session begins, and it ends with a summary.
3. **Given** I closed the app in the middle, **When** I open it, **Then** the button says *Continue*.

### User Story 2 - Take any test (Priority: P1)
1. **Given** the Tests tab, **When** I look at it, **Then** I see 16 tests in three groups and the game Pairs, each with what it measures, its length and my last result.
2. **Given** a finished test, **When** I see the result, **Then** I can open each missed word and add the missed words to my study.

### User Story 3 - Look up a word (Priority: P2)
1. **Given** the Words tab, **When** I type *ran*, **Then** *run* is found.
2. **Given** a word page, **When** I read it, **Then** I see its meanings, sentences, family, parts, spoken sound, my state, and the source of each part.
3. **Given** my Merriam-Webster key, **When** I tap *Look up in Merriam-Webster*, **Then** one request is made and the official entry appears with their logo. It is gone when the app closes.
4. **Given** no key, **When** I open a word page, **Then** I can open the word on merriam-webster.com instead.

### User Story 4 - See progress, set rules, stay safe (Priority: P2)
1. **Given** some weeks of use, **When** I open Progress, **Then** I see my level over time with its range, the letters A to Z, results by skill and subject, my streak and the forecast.
2. **Given** a backup file, **When** I restore it on a new phone, **Then** everything is as it was.
3. **Given** a reminder at 20:00, **When** permission is refused, **Then** the app says how to allow it.

### Edge Cases
- Largest text size: nothing is cut off; long options wrap; columns become rows.
- No sound: Dictation can be skipped, and words that need it are not blocked.
- No network, a wrong key, an unknown word, the daily limit: each has its own message.
- Storage full: the answer is kept in memory, the user is told, and it is saved when possible.

## Requirements
- **FR-001**: Tabs MUST be Today, Tests, Words and Progress. Settings opens from the gear in Today and Progress.
- **FR-002**: The brand (mark, icon in light, dark and tinted, colours, type, gap motif) MUST come from one set of vector shapes and one colour table.
- **FR-003**: Text MUST have a contrast of at least 4.5 to 1 in light and dark.
- **FR-004**: Every screen MUST work on iPhone and iPad, in portrait and landscape, with VoiceOver, with Reduce Motion and at the largest text size.
- **FR-005**: The Merriam-Webster key MUST be kept in the Keychain on this device only. Their replies MUST stay in memory only. At most 1,000 requests a day are made, one per tap.
- **FR-006**: The app MUST show their logo with their content and MUST say it is independent of them.
- **FR-007**: Settings MUST offer: minutes a day, mastery bar, word sets, derived words, offensive words, target retention, reminder, key, backup, sources and licences, erase.
- **FR-008**: CI MUST produce an unsigned IPA.

## Success Criteria
- **SC-001**: UI tests pass on iPhone and iPad for every flow above.
- **SC-002**: Apple's accessibility audit passes on every screen, or the exception is listed with its reason.
- **SC-003**: Search results within 50 ms; first screen within 2 seconds on the simulator.
- **SC-004**: Every screen has been looked at in portrait, landscape, light, dark and the largest text size.

## Assumptions
- The owner installs an unsigned IPA with a free Apple ID. So there are no widgets, no App Groups and no iCloud.
- Whether speech sounds right, reminders arrive and the live Merriam-Webster service answers as documented can only be checked by the owner on a phone.
