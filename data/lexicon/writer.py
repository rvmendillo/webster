"""Writes the finished word database (SQLite). docs/data-sources.md describes the tables."""
import math
import os
import re
import sqlite3

from .headwords import KINDS, SOURCES
from .senses import KEEP_TAGS

POS = ["noun", "verb", "adjective", "adverb", "pronoun", "preposition", "conjunction", "interjection", "determiner", "number", "article",
       "particle", "contraction", "prefix", "suffix", "name"]
WRITTEN_BY = ["oewn", "wiktionary", "webster1913", "gutenberg"]
SYNONYM, ANTONYM = 0, 1
OFFENSIVE, FIELD_FROM_SOURCE, OLD_FASHIONED, CONTEXT = 1, 2, 4, 8

SCHEMA = """
CREATE TABLE meta (key TEXT PRIMARY KEY, value TEXT NOT NULL) WITHOUT ROWID;
CREATE TABLE source (id TEXT PRIMARY KEY, name TEXT NOT NULL, licence TEXT NOT NULL, home TEXT NOT NULL, credit TEXT NOT NULL, gives TEXT NOT NULL) WITHOUT ROWID;
CREATE TABLE field (id INTEGER PRIMARY KEY, name TEXT NOT NULL);
CREATE TABLE label (id INTEGER PRIMARY KEY, name TEXT NOT NULL);
CREATE TABLE word (
  id INTEGER PRIMARY KEY, text TEXT NOT NULL, tier INTEGER NOT NULL, head INTEGER NOT NULL REFERENCES word(id), zipf INTEGER NOT NULL,
  useful INTEGER NOT NULL, difficulty INTEGER NOT NULL, field INTEGER NOT NULL, flags INTEGER NOT NULL, sources INTEGER NOT NULL, ipa TEXT, origin TEXT,
  test INTEGER, leaks INTEGER NOT NULL, near BLOB, against BLOB, misuse BLOB, cefr INTEGER NOT NULL);
CREATE TABLE sense (word INTEGER NOT NULL, ord INTEGER NOT NULL, pos INTEGER NOT NULL, gloss TEXT NOT NULL, labels INTEGER NOT NULL,
  source INTEGER NOT NULL, cluster INTEGER NOT NULL, brief INTEGER NOT NULL, PRIMARY KEY (word, ord)) WITHOUT ROWID;
CREATE TABLE credit (id INTEGER PRIMARY KEY, text TEXT NOT NULL);
CREATE TABLE example (id INTEGER PRIMARY KEY, word INTEGER NOT NULL, sense INTEGER, text TEXT NOT NULL, start INTEGER NOT NULL, length INTEGER NOT NULL,
  form INTEGER, source INTEGER NOT NULL, credit INTEGER, fit INTEGER NOT NULL, near BLOB);
CREATE TABLE link (word INTEGER NOT NULL, sense INTEGER NOT NULL, kind INTEGER NOT NULL, other INTEGER NOT NULL, PRIMARY KEY (word, sense, kind, other)) WITHOUT ROWID;
CREATE TABLE form (text TEXT NOT NULL, word INTEGER NOT NULL, kind INTEGER NOT NULL, ord INTEGER NOT NULL, PRIMARY KEY (text, word, kind)) WITHOUT ROWID;
CREATE TABLE old_entry (word INTEGER PRIMARY KEY, text TEXT NOT NULL);
CREATE TABLE root (id INTEGER PRIMARY KEY, part TEXT NOT NULL, kind TEXT NOT NULL, language TEXT NOT NULL, meaning TEXT NOT NULL);
CREATE TABLE word_root (word INTEGER NOT NULL, root INTEGER NOT NULL, PRIMARY KEY (word, root)) WITHOUT ROWID;
CREATE TABLE passage (id INTEGER PRIMARY KEY, text TEXT NOT NULL, credit INTEGER NOT NULL, difficulty INTEGER NOT NULL);
CREATE TABLE gap (passage INTEGER NOT NULL, start INTEGER NOT NULL, length INTEGER NOT NULL, word INTEGER NOT NULL, form INTEGER, PRIMARY KEY (passage, start)) WITHOUT ROWID;
CREATE TABLE pseudoword (text TEXT PRIMARY KEY) WITHOUT ROWID;
CREATE TABLE exam (id INTEGER PRIMARY KEY, country TEXT NOT NULL, name TEXT NOT NULL, kind INTEGER NOT NULL, value INTEGER NOT NULL, low INTEGER, high INTEGER,
  note TEXT NOT NULL, source TEXT NOT NULL);
"""
INDEXES = """
CREATE INDEX word_text ON word (text COLLATE NOCASE);
CREATE INDEX word_head ON word (head);
CREATE INDEX word_difficulty ON word (difficulty) WHERE head = id;
CREATE INDEX word_field ON word (field, difficulty) WHERE head = id;
CREATE INDEX example_word ON example (word);
CREATE INDEX form_word ON form (word);
CREATE INDEX word_root_root ON word_root (root);
CREATE INDEX gap_word ON gap (word);
"""


def varints(ids):
    """A list of word numbers as bytes: seven bits at a time, lowest first."""
    out = bytearray()
    for n in ids:
        while n > 127:
            out.append(n & 127 | 128)
            n >>= 7
        out.append(n)
    return bytes(out) if ids else None


def old_entry(entries, longest=620):
    """The 1913 entry as one text, cut after a whole meaning."""
    parts = []
    for e in entries:
        head = {"noun": "n.", "verb": "v.", "adjective": "a.", "adverb": "adv."}.get(e["pos"], "")
        meanings = [re.sub(r"\s+", " ", s["text"]).strip() for s in e["senses"]]
        meanings = [m for m in meanings if len(m) > 2]
        if not meanings:
            continue
        numbered = meanings if len(meanings) == 1 else [f"{i}. {m}" for i, m in enumerate(meanings, 1)]
        text, size = [], 0
        for m in numbered:
            if text and size + len(m) > longest:
                break
            text.append(m if len(m) <= longest else m[:longest].rsplit(" ", 1)[0] + "…")
            size += len(m)
        parts.append((head + " " + " ".join(text)).strip())
    return "\n".join(parts[:3])


WORD = re.compile(r"[^\W\d_]+(?:['’-][^\W\d_]+)*")


def shows_use(text, form, fit):
    """Whether a sentence can be the right one in the test Right use. fit: a percentage. The same rule is in QuestionMaker.swift."""
    return fit >= 10 and form != "variant" and len(text) <= 170 and len(WORD.findall(text)) >= 6


def write(path, d, version):
    """d: a dictionary with everything the build steps produced (see data/build.py)."""
    if os.path.exists(path):
        os.remove(path)
    db = sqlite3.connect(path)
    db.executescript("PRAGMA page_size = 4096; PRAGMA journal_mode = OFF; PRAGMA synchronous = OFF;" + SCHEMA)
    heads, head_of = d["heads"], d["head_of"]
    order = sorted(heads, key=lambda w: (-round(100 * d["useful"][w]), -round(d["useful"][w], 4), w.lower(), w))
    number = {w: i for i, w in enumerate(order, 1)}
    db.executemany("INSERT INTO source VALUES (?,?,?,?,?,?)", [(s["id"], s["name"], s["licence"], s["home"], s["credit"], s["gives"]) for s in d["sources"] if s["in_app"]])
    db.executemany("INSERT INTO field VALUES (?,?)", list(enumerate(d["field_names"])))
    db.executemany("INSERT INTO label VALUES (?,?)", list(enumerate(KEEP_TAGS)))
    credits = {}

    def credit(text):
        return credits.setdefault(text, len(credits) + 1) if text else None

    examples, example_number, in_context = [], {}, set()
    for w in order:
        for x in d["examples"].get(w, []):
            sense, text, start, length, source, name, fit, form, near = x
            n = len(examples) + 1
            example_number[(w, text)] = n
            near = near if len(near) >= 3 else []  # a gap needs three wrong words
            fit = max(0, min(100, round(fit * 100)))
            # Fill the gap, Right use, or Which meaning: a sentence that belongs to one of three clearly different meanings
            if near or len(d["misuse"].get(w, [])) >= 2 and shows_use(text, form, fit) or sense is not None and form != "variant" and len({s["cluster"] for s in d["senses"][w]}) >= 3:
                in_context.add(w)
            examples.append((n, number[w], sense, text, start, length, KINDS.index(form) if form else None, WRITTEN_BY.index(source), credit(name),
                             fit, varints([number[c] for c in near])))
    words, senses, links, forms = [], [], set(), []
    for w in order:
        near, how = d["near"].get(w, ([], 0))
        flags = OFFENSIVE * (w in d["offensive"]) | FIELD_FROM_SOURCE * (w in d["field_given"]) | CONTEXT * (w in in_context)
        meanings = d["senses"][w]
        if meanings and set(meanings[0]["tags"]) & {"obsolete", "archaic"}:
            flags |= OLD_FASHIONED
        words.append((number[w], w, heads[w], number[head_of[w]], round(100 * d["zipf"][w]), round(100 * d["useful"][w]), round(100 * d["difficulty"][w]), d["field"][w], flags,
                      d["source_bits"][w], d["ipa"].get(w), d["origin"].get(w), d["test"][w], how, varints([number[c] for c in near]), varints([number[c] for c in d["against"].get(w, [])]),
                      varints([example_number[c] for c in d["misuse"].get(w, []) if c in example_number]), d["cefr"].get(w, 0)))
        for i, s in enumerate(meanings):
            labels = sum(1 << KEEP_TAGS.index(t) for t in s["tags"])
            senses.append((number[w], i, POS.index(s["pos"]), s["gloss"], labels, WRITTEN_BY.index(s["src"]), s["cluster"], s["brief"]))
            for kind, others in ((SYNONYM, s["syn_words"]), (ANTONYM, s["ant_words"])):
                links |= {(number[w], i, kind, number[o]) for o in others if o != w}
        for kind, texts in d["forms"].get(w, {}).items():
            forms += [(t, number[w], KINDS.index(kind), i) for i, t in enumerate(texts)]
    db.executemany(f"INSERT INTO word VALUES ({','.join('?' * 18)})", words)
    db.executemany("INSERT INTO sense VALUES (?,?,?,?,?,?,?,?)", senses)
    db.executemany(f"INSERT INTO example VALUES ({','.join('?' * 11)})", examples)
    db.executemany("INSERT INTO link VALUES (?,?,?,?)", sorted(links))
    db.executemany("INSERT OR IGNORE INTO form VALUES (?,?,?,?)", sorted(forms))
    db.executemany("INSERT INTO old_entry VALUES (?,?)", [(number[w], t) for w in order if (t := d["old_entries"].get(w))])
    db.executemany("INSERT INTO root VALUES (?,?,?,?,?)", [(i, *r[:4]) for i, r in enumerate(d["roots"], 1)])
    db.executemany("INSERT INTO word_root VALUES (?,?)", sorted((number[w], i + 1) for w, rs in d["word_roots"].items() for i in rs))
    for n, p in enumerate(d["passages"], 1):
        db.execute("INSERT INTO passage VALUES (?,?,?,?)", (n, p["text"], credit(p["credit"]), round(100 * p["difficulty"])))
        db.executemany("INSERT INTO gap VALUES (?,?,?,?,?)", [(n, start, length, number[w], KINDS.index(form) if form else None) for w, start, length, form in p["gaps"]])
    db.executemany("INSERT INTO credit VALUES (?,?)", [(i, t) for t, i in credits.items()])
    db.executemany("INSERT INTO pseudoword VALUES (?)", [(w,) for w in d["pseudowords"]])
    db.executemany("INSERT INTO exam VALUES (?,?,?,?,?,?,?,?,?)", [(i, *row) for i, row in enumerate(d["exams"], 1)])
    count = lambda sql: db.execute(sql).fetchone()[0]
    meta = {"version": version, "words": len(words), "families": count("SELECT count(*) FROM word WHERE head = id")}
    for i, name in enumerate(("core", "more", "old")):
        meta[name + "_words"] = count(f"SELECT count(*) FROM word WHERE tier = {i}")
        meta[name + "_families"] = count(f"SELECT count(*) FROM word WHERE tier = {i} AND head = id")
    db.executemany("INSERT INTO meta VALUES (?,?)", [(k, str(v)) for k, v in sorted(meta.items())])
    db.executescript(INDEXES)
    db.commit()
    db.execute("VACUUM")
    db.execute("ANALYZE")
    db.close()
    return meta
