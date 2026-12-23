# Decision log

Every request and correction made while the app was built, in order, with what was decided and the version that shipped it. Dates are UTC. "Answer" means a choice picked from options offered during planning.

## 23 Dec 2026: first version

| Request | Decision | Shipped |
|---|---|---|
| "create me a native ios with branding. i want to master all words in merriam webster dictionary but to minimize the words i need to study, add various tests to know my level of knowledge, my comprehension of the context, and more. follow spec driven development from basic bodice repo. test thoroughly" | A native SwiftUI app, **Lacuna**. Word families, a level test and checks before teaching keep the study list short. Sixteen tests cover level, meaning and context. The BMAD, Spec Kit and OpenSpec setup is copied from `basic_bodice` at `7470ce4`. | 1.0.0 |
| Answer: word source "Offline + M-W key (Recommended)" | Open dictionaries ship in the app. The official entry appears on a word's page, on a tap, with the user's own free key. Merriam-Webster's terms forbid copying their word list or automated lookups, so the app never claims to hold it. | 1.0.0 |
| Answer: brand "Lacuna (Recommended)" | "Find the gaps. Fill them." Ink navy, marigold, cream; serif headwords; a logo with a gap in it. | 1.0.0 |
| Answer: mastery bar "all but use meaning only by default" | Three bars in Settings: Meaning, Meaning + context, Everything. Meaning is the default. | 1.0.0 |
| Answer: AI grading "Leave it out" | No free-text test and no AI. The app marks every answer exactly. | 1.0.0 |
| "you can add words from other popular dictionaries not found on merriam" | Two more sets. **More**: words from Wiktionary that are really used but are not in Core. **Old**: words only in Webster's 1913, off by default. Collins, Oxford and other commercial lists are under copyright, so they are not used. | 1.0.0 |
| Plan approved | One commit on `main` so that a pull request has a base; BMAD's unattended route; reviews run in the main session. | 1.0.0 |
| Plan approved again, twice | The first estimates were corrected: counts of the word sets, a model used only while building, judged difficulties for the rarest words. | 1.0.0 |
| "if you can add an option to simplify the test but can still accurately and precisely evaluate my current skill level thats better" | The Level test was rebuilt around the simple form: pages of words on which one taps those one knows. On simulated learners it turned out to be more exact than the first design with single questions (median error 2.5% against 3.2%), because it collects more answers in less time. It is the default. The Full test adds 20 questions about meaning. | 1.0.0 |
| "maybe you can cross reference with national standardized tests across countries" | A section "How this compares": the Common European Framework, exams and school systems of nine countries and regions, and native speakers of 20 and 60. Only numbers that the organisers or researchers published are used, each with its source; exams without one are not listed. The words graded by two open lists also check the difficulty of our words. | 1.0.0 |
