## ADDED Requirements

### Requirement: A short test of vocabulary size
The Level test SHALL ask at most 60 questions: real words, made-up words, and checks of the meaning of words just claimed. It SHALL give the number of Core families known with a 90% range.

#### Scenario: A result
- **WHEN** the Level test ends
- **THEN** the number of families known, its range and the number left SHALL be shown

#### Scenario: Claiming too much
- **WHEN** made-up words are claimed as known
- **THEN** the estimate SHALL be lower than without those claims, and the result SHALL say so

#### Scenario: Ending early
- **WHEN** the range is narrow enough and the minimum of made-up words and checks is met
- **THEN** the test SHALL end before 60 questions

### Requirement: An estimate proved on simulated learners
On 1,000 simulated learners, among them over-claimers, specialists and learners who do not fit the model, the median error SHALL be at most 3% of the Core families, and the 90% range SHALL hold the truth for at least 85%.

#### Scenario: The simulation
- **WHEN** the tests of the package run
- **THEN** the simulation SHALL run with a fixed seed and meet both limits

### Requirement: Levels by subject
The chance of knowing a word SHALL take its subject into account when there are answers in that subject. A Field test SHALL ask 20 words of one subject.

#### Scenario: A specialist
- **WHEN** a learner does better in *Plants* than their level predicts
- **THEN** the chance of knowing other plant names SHALL rise

### Requirement: An audit with a margin of error
The Dictionary Audit SHALL ask 50 words drawn evenly from the families of the chosen sets and SHALL show the score with its margin of error.

#### Scenario: Audit
- **WHEN** 50 answers are given
- **THEN** the share known SHALL be shown with a 90% range
