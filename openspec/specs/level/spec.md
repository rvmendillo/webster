# level Specification

## Purpose

How the level from 0 to 100 is measured over every word family, how exact it is, and what it is compared with.

## Requirements

### Requirement: A test at the level of the person
The Complete Level test, the default, SHALL show two pages of twelve words, two of them made up, and then ask up to 70 questions one at a time, half of them about a word in a sentence. The difficulty of each next word SHALL follow all answers before it. The level so far, with its range, SHALL be on the screen.

#### Scenario: The questions follow the answers
- **WHEN** a question is answered right or wrong
- **THEN** the level SHALL be worked out again and the next word SHALL be about as hard as the level is likely to be

#### Scenario: Someone who answered a lot before
- **WHEN** a Level test begins after hundreds of answers
- **THEN** those SHALL count together no more than 20 answers of the test, ten right answers in a row SHALL raise the level by at least 3 of 100, and the result SHALL be the level of the app, also after it is opened again

### Requirement: Three lengths
The user SHALL choose between the Complete test, a Deep test with up to 150 questions and a Quick test with eight pages of words and no questions. Questions SHALL stop early when the range is narrow enough. Each length SHALL give the number of families known with a 90% range.

#### Scenario: A result
- **WHEN** the Level test ends
- **THEN** the number of families known, its range and the number left SHALL be shown

#### Scenario: Claiming too much
- **WHEN** made-up words are tapped as known
- **THEN** the estimate SHALL be lower than without those claims, and the result SHALL say so

#### Scenario: Going on
- **WHEN** a Quick test is over and the user wants it more exact
- **THEN** the questions SHALL follow, and the result SHALL be worked out again

### Requirement: The level counts every word
The level SHALL go from 0 to 100 and SHALL count every family of every set, whatever sets are studied. The level SHALL be 100 after a Complete or Deep test without a mistake, until the next mistake, and when right answers have proven every family. A claim SHALL NOT count as proof. Every family SHALL be possible to ask, and tests SHALL prefer words that were never asked.

#### Scenario: Everything right
- **WHEN** every question of a Complete test was answered right and every real word on its pages was tapped, but no made-up one
- **THEN** the test SHALL have reached the hardest words and the level SHALL be 100

#### Scenario: One word is missing
- **WHEN** every family but one is proven, and that one is only claimed
- **THEN** the level SHALL be 99

#### Scenario: Every word
- **WHEN** every family is proven
- **THEN** the level SHALL be 100

### Requirement: An estimate proved on simulated learners
On 1,000 simulated learners, among them over-claimers, specialists and learners who do not fit the model, the median error SHALL be at most 3% of all families, and the 90% range SHALL hold the truth for at least 85%. This SHALL hold for every length.

#### Scenario: The simulation
- **WHEN** the tests of the package run
- **THEN** the simulation SHALL run with a fixed seed and meet both limits

### Requirement: Levels by subject
The chance of knowing a word SHALL take its subject into account when there are answers in that subject. A Field test SHALL ask 20 words of one subject.

#### Scenario: A specialist
- **WHEN** a learner does better in *Plants* than their level predicts
- **THEN** the chance of knowing other plant names SHALL rise

### Requirement: A comparison with exams and native speakers
The result SHALL be set beside the levels of the Common European Framework, exams or school systems of at least eight countries, and native speakers. Each number SHALL name its published source. The app SHALL say that the comparison is about vocabulary only.

#### Scenario: A national exam
- **WHEN** the user looks at the exam of a country
- **THEN** what it expects, whether the vocabulary reaches it, and the source SHALL be shown

#### Scenario: Native speakers
- **WHEN** the user looks at native speakers of an age
- **THEN** the share of them who know fewer words SHALL be shown, with a range

### Requirement: An audit with a margin of error
The Dictionary Audit SHALL ask 50 words drawn evenly from the families of the chosen sets and SHALL show the score with its margin of error.

#### Scenario: Audit
- **WHEN** 50 answers are given
- **THEN** the share known SHALL be shown with a 90% range

### Requirement: Checking every word
A setting, off by default, SHALL turn off every assumption: a word SHALL leave the list only through right answers or study, and "I know it" SHALL NOT count as proof.

#### Scenario: An easy word
- **WHEN** *Check every word* is on and the level makes a word nearly certain
- **THEN** the word SHALL stay on the list until it was answered right in two kinds of question
