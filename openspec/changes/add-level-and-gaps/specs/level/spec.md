## ADDED Requirements

### Requirement: A short test of vocabulary size
The Short Level test SHALL show eight pages of twelve words, two of them made up, and SHALL ask only which words the user knows. The Full Level test SHALL add 20 questions about the meaning of words that were tapped. Both SHALL give the number of Core families known with a 90% range.

#### Scenario: A result
- **WHEN** the Level test ends
- **THEN** the number of families known, its range and the number left SHALL be shown

#### Scenario: Claiming too much
- **WHEN** made-up words are tapped as known
- **THEN** the estimate SHALL be lower than without those claims, and the result SHALL say so

#### Scenario: Going on
- **WHEN** a Short test is over and the user wants it more exact
- **THEN** the questions about meaning SHALL follow, and the result SHALL be worked out again

### Requirement: An estimate proved on simulated learners
On 1,000 simulated learners, among them over-claimers, specialists and learners who do not fit the model, the median error SHALL be at most 3% of the Core families, and the 90% range SHALL hold the truth for at least 85%. This SHALL hold for the Short and for the Full test.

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
