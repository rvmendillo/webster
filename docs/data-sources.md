# Data sources

Every word, meaning, sentence and passage in the app comes from one of these. `data/sources.json` holds the exact address and SHA-256 of each file. The app shows this list under *Settings › Sources and licences*.

| Source | Gives | Licence | Credit |
|---|---|---|---|
| [Open English WordNet 2025](https://en-word.net/) | meanings, synonyms, opposites, sentences, sounds | CC BY 4.0 | Open English WordNet contributors; derived from Princeton WordNet |
| [WordNet 3.0](https://wordnet.princeton.edu/) | how often each meaning was met in tagged text, so that the most used meaning comes first | WordNet licence | Princeton University |
| [ENABLE](https://norvig.com/ngrams/) | which words are in Core | Public domain | Alan Beale and Mendel Cooper |
| [12Dicts 6.0.2](http://wordlist.aspell.net/12dicts/) | which words are in Core | Public domain; some lists use AGID, copyright Kevin Atkinson, free to use with notice | Alan Beale |
| [YAWL 0.3.2](https://github.com/elasticdog/yawl) | which words are in More | Public domain | Mendel Cooper |
| [English Wiktionary](https://en.wiktionary.org/), extracted by [kaikki.org](https://kaikki.org/dictionary/English/) | meanings, inflected forms, origins, word building, sentences, sounds | CC BY-SA 4.0 | Wiktionary contributors; extracted with wiktextract by Tatu Ylonen |
| [Webster's Unabridged Dictionary, 1913](https://www.gutenberg.org/ebooks/29765) | the Old set, and the 1913 entry on a word's page | Public domain in the United States | Noah Porter, editor; G. & C. Merriam Company |
| [wordfreq 3.1.1](https://github.com/rspeer/wordfreq) | how common each word is | Apache 2.0 (code), CC BY-SA 4.0 (data) | Robyn Speer |
| [Project Gutenberg books](https://huggingface.co/datasets/common-pile/project_gutenberg_filtered) (Common Pile, public-domain part) | sentences and reading passages | Public domain in the United States | the author and book named with each sentence |

Used only while building, and not in the app:

| Source | Used for | Licence |
|---|---|---|
| [all-MiniLM-L6-v2](https://huggingface.co/sentence-transformers/all-MiniLM-L6-v2), a small open language model, and its tokenizer | comparing two definitions, so that a wrong option is not secretly right and a word does not join a family it only looks like | Apache 2.0 |
| [Project Gutenberg catalogue](https://www.gutenberg.org/ebooks/offline_catalogs.html) | the author and title of each book | Public domain |
| [Word prevalence norms](https://link.springer.com/article/10.3758/s13428-018-1077-9) for 62,000 words (Brysbaert, Mandera, McCormick and Keuleers, 2019) | choosing the weights that predict how hard a word is | May not be passed on, so the file is not in this repository. Only the fitted weights are (`data/difficulty.json`) |

Because meanings, sentences and origins from Wiktionary are under CC BY-SA 4.0, the word database (`data/lexicon.sqlite.xz`) is offered under [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/) as a whole. Parts from other sources keep their own licence.

## Merriam-Webster

The database holds nothing taken from Merriam-Webster's site or API, and it is not their word list. Their terms do not allow it to be copied, and no script here asks them for anything.

Core is likely to be close to their Collegiate Dictionary all the same. ENABLE's author writes in the [notes to the list](https://sources.debian.org/data/main/s/scowl/5-4/r/enable/ENABLE.DOC) that its words of more than eight letters came from Merriam-Webster's Collegiate Dictionary, 10th edition. How close cannot be measured without breaking their terms, so the app does not give a number.

The official entry is shown only on a word's page, on request, with the user's own key ([dictionaryapi.com](https://dictionaryapi.com/)). It is never stored.

## Judgements made here

| File | What it is |
|---|---|
| `data/judged.tsv` | For 210 rare words, the share of adults likely to know them. No published numbers exist for such words, so the AI that wrote this app judged them. They correct the difficulty of rare words. The user's own answers replace the guess. |
| `data/roots.tsv` | 414 prefixes, roots and suffixes with their meaning and examples, written for this app |
| `data/pseudowords.txt` | 214 made-up words for the Level test. None is in any source, and none is one letter away from a common word. |
| `data/apart.txt` | Pairs of words that the rules put in one family and that a reader found unrelated |

## The database

`data/lexicon.sqlite.xz` is a SQLite file, built by `data/build.py`, checked by `data/verify.py` and unpacked by `ios/bootstrap.sh`. The app opens it read-only.

| Table | Holds |
|---|---|
| `meta` | version and counts |
| `source`, `credit` | the sources above, and the authors and books of sentences |
| `field`, `label` | the names of subjects, and of labels such as *archaic* |
| `word` | spelling, set (`tier`: 0 Core, 1 More, 2 Old), family head, frequency and difficulty (both times 100), subject, marks, sources (bits), sound, origin, the meaning to test, wrong options (`near`) and sentences of misuse |
| `sense` | meanings in order of use, with part of speech, labels, source, and a group number shared by near-identical meanings |
| `example` | sentences, the position of the word in them (counted in Unicode characters), its form, source, how well the sentence explains the word (`fit`), and wrong options for a gap |
| `link` | synonyms (0) and opposites (1) of a meaning |
| `form` | inflected forms and variant spellings, each leading to its word |
| `old_entry` | the 1913 entry |
| `root`, `word_root` | word parts, and which words have them |
| `passage`, `gap` | reading passages and their gaps |
| `pseudoword` | made-up words |

Words are numbered in the order they are best learned: the most frequent first. Lists of word numbers (`near`, `misuse`) are stored as variable-length integers, seven bits at a time, lowest first.

Difficulty is on a natural-log scale. At 0, half of adults are predicted to know the word; at +1, about 27%; at −1, about 73%. On 57,848 words left out in turn while fitting, the prediction correlates at 0.84 with the published share, and is off by 5.5 percentage points in the middle case.
