# quality Specification

## Purpose

What must hold for a release: tests, accessibility, speed, documents and the app file.

## Requirements

### Requirement: Every flow is tested on both devices
UI tests SHALL run on an iPhone and an iPad simulator and SHALL cover onboarding, a full session, all 16 tests, search, the word page, Merriam-Webster against a made-up server, backup with erase and restore, and a session continued after the app is closed.

#### Scenario: A push
- **WHEN** a commit is pushed to the branch
- **THEN** CI SHALL run these tests, and a failure SHALL fail the build

### Requirement: Every screen is seen
Each screen SHALL be captured in portrait, landscape, light, dark and the largest text size, and SHALL pass Apple's accessibility audit or be listed with its reason in `docs/testing.md`.

#### Scenario: Audit
- **WHEN** the audit finds an issue that is not on the list
- **THEN** the test SHALL fail

### Requirement: Fast enough
Search SHALL answer within 50 ms. The first screen SHALL appear within 2 seconds on the simulator.

#### Scenario: Search
- **WHEN** three letters are typed
- **THEN** the results SHALL be ready within 50 ms

### Requirement: An app file to install
CI SHALL make an unsigned IPA on every push, and `docs/install.md` SHALL explain how to install it with a free Apple ID.

#### Scenario: Install
- **WHEN** the owner follows the guide
- **THEN** the steps SHALL need no paid developer account

### Requirement: Honest test report
`docs/testing.md` SHALL list what is tested, the error rates of the samples read by eye, and what was not tested.

#### Scenario: Not tested
- **WHEN** something can be checked only on a real phone
- **THEN** the document SHALL say so
