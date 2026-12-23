# Security

Lacuna has no account, no server and no analytics. The app works offline. One feature uses the network, and only when you ask for it: the lookup in Merriam-Webster's dictionary.

## What is protected

| What | Where it is | Protection |
|---|---|---|
| Your answers, schedule and settings | `progress.sqlite` in the app's own folder | iOS file protection: the file is encrypted until the first unlock after a restart. Other apps cannot read it |
| Your Merriam-Webster key | Keychain, on this device only | Not in backups, not in the progress file, not in logs. It is sent only to `www.dictionaryapi.com`, over HTTPS |
| Merriam-Webster's text and logo | Memory, until you close the app | Never written to disk. Their terms forbid storing it |
| Your backups (`.lacuna` files) | Where you put them | They hold every answer you gave, but no key. Anyone who gets the file can read your answers |

## Threats and answers

The list follows the OWASP Mobile Top 10 (2024) where it applies to an app without a server.

| Threat | Answer | Proof |
|---|---|---|
| **M1 Improper credential use.** The key leaks through the repository, CI or a log | The key is typed by you and goes to the Keychain. A test searches the repository for keys. No code prints it | `tests/process.test.mjs`, `MerriamWebsterTests` |
| **M2 Inadequate supply chain security.** A dependency or a build action is replaced | The app has no third-party code. GitHub actions are pinned to a commit. The build tools of the word database are pinned to a version | `tests/process.test.mjs` |
| **M4 Insufficient input validation.** A crafted backup file harms the app | A backup is opened read-only and checked before anything is replaced: the marker of the app, the version, SQLite's integrity check, the exact list of tables, and no triggers or views. If a check fails, your progress stays as it was | `BackupTests` |
| **M4.** A search text or a word changes a database query | Every query uses bound values. No query is put together from text you type | `Database.swift`, `LexiconTests` |
| **M4.** A reply from Merriam-Webster is malformed or hostile | The reply is read into plain text runs. Unknown markup is dropped. There is no web view and no code in it can run | `OfficialReplyTests` |
| **M5 Insecure communication** | HTTPS only. App Transport Security has no exceptions in the released app | `ios/project.yml` |
| **M6 Inadequate privacy controls** | No tracking and no analytics. The privacy manifest declares that no data is collected | `PrivacyInfo.xcprivacy` |
| **M8 Security misconfiguration** | No URL scheme and no app extension. The only document type is the backup | `ios/project.yml` |
| **M9 Insecure data storage** | File protection for progress, Keychain for the key | `ProgressStore`, `KeyStore.swift` |

M3 (authentication), M7 (binary protections) and M10 (cryptography) do not apply: there is no account, the source code is public, and the app has no cryptography of its own.

## When a word is looked up

One tap makes one request. It holds the word and your key, and nothing about you or your progress. Merriam-Webster sees the word, the key and your network address, like any web site you visit. The app counts the lookups and stops at 1,000 a day, the most their terms allow.

## Reporting a problem

Open an issue in this repository. Do not put your Merriam-Webster key or a backup file in it.
