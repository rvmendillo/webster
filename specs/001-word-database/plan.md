# Implementation Plan: The word database

**Branch**: `claude/gallant-pasteur-15sg66` | **Date**: 2026-12-23 | **Spec**: [spec.md](./spec.md)

## Summary
Python scripts read ten open sources, choose the words, group them into families, estimate how hard each one is, collect sentences, prepare wrong options, and write one read-only SQLite file. The file is committed compressed. The app never changes it.

## Technical Context
- **Language**: Python 3.12, run with `uv` (dependencies pinned in the header of `data/build.py`)
- **Storage**: SQLite, committed as `data/lexicon.sqlite.xz`
- **Testing**: `data/test_lexicon.py` (the build code, on small inputs), `data/verify.py` (the finished file; standard library only)
- **Scale**: about 154,000 words, 255,000 meanings, 92,000 families; 10 GB of downloads; about 40 minutes on four cores
- **Constraints**: the committed file stays under 50 MB; CI only verifies it, because the sources are too large to download on each run

## Constitution Check
- **I (Merriam-Webster's terms)**: no Merriam-Webster page, list or API is read. Webster's 1913 is in the public domain in the United States. PASS
- **II (tested, content too)**: the build code has unit tests, the file has checks that are themselves tested by damaging a small file, and samples are read by eye. PASS
- **III (honest numbers)**: difficulty is a prediction. `data/difficulty.json` holds its measured error; the rarest words rest on 210 judgements by the AI author, and `docs/data-sources.md` says so. PASS
- **IV (offline)**: everything ships in the app. PASS
- **V (OWASP)**: downloads are checked against SHA-256 before use; nothing downloaded is executed; the app opens the file read-only. PASS
- **VI (open data, credited)**: `data/sources.json` lists every source with its licence, stored in the file and shown in the app. The published norms used to tune difficulty may not be passed on, so only the fitted weights are committed. PASS

## Design

| Step (`data/build.py`) | Module | Result |
|---|---|---|
| extract, pool | `wiktionary`, `oewn`, `webster1913`, `lists` | everything each source says about each spelling |
| words | `headwords` | sets, variants folded, inflected forms mapped to their word |
| senses | `senses`, `embed` | meanings, the main one first (WordNet 3.0 usage counts, then agreement with Wiktionary), near-identical ones grouped |
| families | `families`, `data/apart.txt` | one head per family, with the reason for each link |
| levels | `difficulty`, `fields`, `flags`, `inflect` | difficulty, frequency, subject, offensive marks, table of forms |
| harvest, sentences | `books`, `sentences` | up to seven sentences per word, best context first |
| options, context | `options`, `gaps` | the meaning to test, wrong options, gap options, sentences of misuse |
| passages | `passages` | paragraphs chosen to cover as many families as possible |
| write | `writer`, `roots`, `pseudowords` | the file |

A small open model (all-MiniLM-L6-v2) compares definitions. It keeps near-synonyms out of the wrong options and unrelated words out of families. It runs only while building; nothing of it ships.

**Difficulty** is on a natural-log scale: 0 is a word half of adults know, +1 is harder. It is a linear model of frequency, word lists, length, family frequency and subject, fitted to published norms for 58,000 of our words (correlation 0.84 on words left out of the fit).

The tables are described in `docs/data-sources.md`.
