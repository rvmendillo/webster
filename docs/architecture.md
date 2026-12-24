# Architecture v1.0

A SwiftUI app with no third-party code. All logic is in one Swift package that also builds and is tested on Linux. The words ship as a read-only SQLite file made by a Python script from open data.

```
data/build.py  ->  data/lexicon.sqlite.xz  ->  ios/bootstrap.sh  ->  Lacuna.app/lexicon.sqlite (read only)
                                                                        |
                                     ios/LacunaKit (logic, view models) + ios/Lacuna (SwiftUI)
                                                                        |
                                              Application Support/progress.sqlite (protected)
```

| Part | Role |
|---|---|
| `data/build.py` | Builds the word database from the sources pinned in `data/sources.json`. Nothing in it runs on the phone. |
| `data/verify.py` | Checks the built database: integrity, counts, licences, sentence positions, families. |
| `ios/LacunaKit` | The package. Folders under `Sources/LacunaKit`: |
| &nbsp;&nbsp;`Database/` | A small wrapper over the system SQLite. |
| &nbsp;&nbsp;`Lexicon/` | Reads words, senses, sentences, families, roots, passages; search. |
| &nbsp;&nbsp;`Level/` | The level model, the level tests, assumed-known words and their checks. |
| &nbsp;&nbsp;`Study/` | FSRS-6, mastery bars, daily plan, forecast, the study session. |
| &nbsp;&nbsp;`Quiz/` | The twelve question types and their marking. |
| &nbsp;&nbsp;`Progress/` | The user's answers, cards, settings and backups. |
| &nbsp;&nbsp;`MerriamWebster/` | The API client: one request per tap, daily counter, reply parsing. |
| &nbsp;&nbsp;`Brand/` | The colours, with their contrast tested, and the logo as a path. |
| &nbsp;&nbsp;`Models/` | Observable view models, one per screen, so that screen behaviour is tested without a simulator. |
| `ios/Lacuna` | SwiftUI views, brand, and the few things only iOS has: Keychain, speech, notifications, file picker. |
| `ios/LacunaUITests` | Flows, screenshots and accessibility audits on iPhone and iPad. |

## Decisions

- **One package, one app target.** Views hold no logic. Anything with an `if` that matters lives in the package, where it is covered.
- **Progress is keyed by the word's spelling**, not by a row number, so a new word database never breaks saved progress.
- **Every answer is kept** in an append-only table. Estimates and mastery are worked out from it, so a better model can be applied to old answers.
- **The word database is opened read-only and immutable** from the app bundle. It is never copied.
- **Randomness is injected.** Every shuffle and pick takes a generator, so tests are repeatable.
- **The clock is injected** for the same reason.
- **`UITests` is a build configuration of its own.** It alone holds the prepared learner, the made-up Merriam-Webster replies and the other launch arguments of the UI tests, so the app that is installed has none of them.
- **No widgets, no App Groups, no iCloud entitlement.** The owner installs an unsigned app with a free Apple ID, which cannot use them.

The word database is described in [data sources](data-sources.md), the level and study methods in `specs/002-level-and-gaps/plan.md` and `specs/003-study-and-tests/plan.md`.
