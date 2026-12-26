## RENAMED Requirements
- FROM: `### Requirement: Three lengths`
- TO: `### Requirement: Four lengths`

## MODIFIED Requirements
### Requirement: Four lengths
The user SHALL choose between the Complete test, a Deep test with up to 150 questions a Quick test with eight pages of words and no questions, and a test In sentences. Questions SHALL stop early when the range is narrow enough. Each length SHALL give the number of families known with a 90% range.

#### Scenario: A result
- **WHEN** the Level test ends
- **THEN** the number of families known, its range and the number left SHALL be shown

#### Scenario: Claiming too much
- **WHEN** made-up words are said to be known
- **THEN** the estimate SHALL be lower than without those claims, and the result SHALL say so

#### Scenario: Going on
- **WHEN** a Quick test or a test In sentences is over and the user wants it more exact
- **THEN** the questions SHALL follow, and the result SHALL be worked out again

## ADDED Requirements
### Requirement: Words in sentences
The test In sentences SHALL show pages of short real sentences with one marked word each, about as hard as the level is likely to be. The user SHALL tap the words they do not know. One word on each page SHALL be made up. After the pages the test SHALL ask about ten of the words that were said to be known, those first about which the answer says most. A word without a fitting sentence SHALL be replaced by one that is about as hard. This test alone SHALL NOT give level 100.

#### Scenario: Saying too much
- **WHEN** someone taps nothing but answers the questions wrong
- **THEN** the level SHALL be clearly lower than the pages alone would make it

#### Scenario: Opened again
- **WHEN** the app is opened again after the test
- **THEN** the level SHALL be the one the test found

#### Scenario: Tapped or not
- **WHEN** a word is tapped
- **THEN** it SHALL be marked by more than colour, VoiceOver SHALL say so, and a second tap SHALL take the mark back
