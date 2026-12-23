# Story 3.1: Scheduler, mastery, plan and forecast

Status: ready-for-dev

Spec Kit feature: `specs/003-study-and-tests/`. OpenSpec change: `add-study-and-tests`.

## Story
As a learner, I want each word to come back just before I forget it, and to see when I will finish.

## Acceptance Criteria
1. The scheduler is FSRS-6 with its default parameters. It equals `py-fsrs` 6.3.4 to 1e-9 on 500 generated histories.
2. A new word starts with check questions. Two right answers of different types mark it known with no lesson. A wrong answer opens its lesson.
3. A word is mastered when each skill of the chosen bar is passed, and passed again 21 days or more after the first pass. Changing the bar changes the count at once, from the kept answers.
4. The daily plan fits the chosen minutes: reviews first, then new words, then checks of assumed words.
5. The forecast gives a range of finish dates from the user's own pace.
6. Every answer is saved at once. A session continues after the app is closed.
7. A backup holds everything and can be restored. A damaged or foreign file is refused, and the current progress stays as it was.
