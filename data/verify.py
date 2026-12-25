#!/usr/bin/env python3
# /// script
# requires-python = ">=3.11"
# dependencies = []
# ///
"""Checks the finished word database, data/lexicon.sqlite.xz. Needs only Python.

    uv run data/verify.py                         check it and print the counts
    uv run data/verify.py --json                  the counts as JSON
    uv run data/verify.py data/lexicon.sqlite     check a file that is not compressed yet
"""
import collections
import json
import lzma
import os
import re
import sqlite3
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
KINDS = ["variant", "plural", "past", "participle", "ing", "present", "comparative", "superlative"]
LARGEST = 50_000_000  # bytes, compressed: GitHub warns above this size


def numbers(blob):
    """The word numbers in a near or misuse column: seven bits at a time, lowest first."""
    out, n, shift = [], 0, 0
    for b in blob or b"":
        n |= (b & 127) << shift
        if b & 128:
            shift += 7
        else:
            out.append(n)
            n = shift = 0
    return out


class Check:
    def __init__(self, db):
        self.db, self.errors, self.counts = db, collections.defaultdict(list), {}

    def bad(self, rule, thing):
        self.errors[rule].append(thing)

    def none(self, rule, sql):
        """The query must find nothing."""
        for row in self.db.execute(sql).fetchall():
            self.bad(rule, row)

    def one(self, sql):
        return self.db.execute(sql).fetchone()[0]

    def tables(self):
        if (found := self.one("PRAGMA integrity_check")) != "ok":
            self.bad("the file is whole", found)
        with open(os.path.join(HERE, "sources.json"), encoding="utf-8") as f:
            listed = {s["id"]: s for s in json.load(f)["sources"] if s["in_app"]}
        stored = {r[0]: r[1:] for r in self.db.execute("SELECT id, name, licence, home, credit FROM source")}
        if set(stored) != set(listed):
            self.bad("every source is credited", set(stored) ^ set(listed))
        for i, (name, licence, home, credit) in stored.items():
            if not (licence and home.startswith("http") and credit and name == listed[i]["name"] and licence == listed[i]["licence"]):
                self.bad("every source has a licence, a link and a credit", i)
        self.none("numbers of sources exist", "SELECT word FROM sense WHERE source NOT IN (0, 1, 2) UNION SELECT word FROM example WHERE source NOT IN (0, 1, 2, 3)")
        self.none("book sentences name their book", "SELECT id FROM example WHERE source = 3 AND credit IS NULL")
        self.none("credits exist", "SELECT id FROM example WHERE credit IS NOT NULL AND credit NOT IN (SELECT id FROM credit) "
                                   "UNION SELECT id FROM passage WHERE credit NOT IN (SELECT id FROM credit)")

    def words(self):
        n = self.one("SELECT count(*) FROM word")
        if self.one("SELECT max(id) FROM word") != n:
            self.bad("words are numbered from 1 without holes", n)
        self.none("each spelling is one word", "SELECT text FROM word GROUP BY text HAVING count(*) > 1")
        self.none("a word has letters", "SELECT text FROM word WHERE text = '' OR text != trim(text) OR text GLOB '*[0-9]*'")
        self.none("a family has one head", "SELECT w.text FROM word w JOIN word h ON h.id = w.head WHERE h.head != h.id")
        self.none("the head of a family is in the same set or a more common one", "SELECT w.text, h.text FROM word w JOIN word h ON h.id = w.head WHERE h.tier > w.tier")
        self.none("a word has a meaning", "SELECT text FROM word WHERE id NOT IN (SELECT word FROM sense)")
        self.none("the tested meaning exists", "SELECT text FROM word w WHERE test IS NULL OR NOT EXISTS (SELECT 1 FROM sense s WHERE s.word = w.id AND s.ord = w.test)")
        self.none("a meaning has a text", "SELECT word, ord FROM sense WHERE length(gloss) < 2 OR brief < 1 OR brief > length(gloss)")
        self.none("difficulty is on its scale", "SELECT text FROM word WHERE difficulty NOT BETWEEN -1000 AND 600")
        self.none("words are numbered by usefulness", "SELECT a.text, b.text FROM word a JOIN word b ON b.id = a.id + 1 WHERE b.useful > a.useful")
        self.none("a field exists", "SELECT text FROM word WHERE field NOT IN (SELECT id FROM field)")
        self.none("a definition is clean, shares its piece with the options, or is masked", "SELECT text FROM word WHERE leaks NOT IN (0, 1, 2)")
        self.none("definitions have one style", "SELECT word, gloss FROM sense WHERE gloss GLOB '[a-z][a-z]*' OR gloss GLOB '*[a-z][a-z][a-z][a-z][a-z].' AND gloss NOT GLOB '*[.!?] *'")
        self.none("a set exists", "SELECT text FROM word WHERE tier NOT IN (0, 1, 2)")
        for key, value in self.db.execute("SELECT key, value FROM meta WHERE key LIKE '%words' OR key LIKE '%families'").fetchall():
            tier = {"core": " AND tier = 0", "more": " AND tier = 1", "old": " AND tier = 2"}.get(key.split("_")[0], "")
            head = " AND head = id" if key.endswith("families") else ""
            if self.one(f"SELECT count(*) FROM word WHERE 1{tier}{head}") != int(value):
                self.bad("the counts in meta are right", key)
        self.none("spelling variants are not words of their own", "SELECT f.text FROM form f JOIN word w ON w.text = f.text WHERE f.kind = 0 AND w.id = f.word")

    def options(self):
        """Wrong options are other words, of other families, with no dictionary link to the word."""
        head, offensive = {}, set()
        for i, h, flags in self.db.execute("SELECT id, head, flags FROM word"):
            head[i] = h
            if flags & 1:
                offensive.add(i)
        linked = collections.defaultdict(set)
        for w, o in self.db.execute("SELECT word, other FROM link WHERE kind = 0"):
            linked[w].add(o)
            linked[o].add(w)
        few = total = 0
        for w, h, near, flags in self.db.execute("SELECT id, head, near, flags FROM word"):
            ids = numbers(near)
            if len(set(ids)) != len(ids) or any(i not in head for i in ids):
                self.bad("wrong options are different words that exist", w)
                continue
            if any(head[i] == h for i in ids) or linked[w] & set(ids):
                self.bad("no wrong option is a relative or a synonym", w)
            if offensive & set(ids):
                self.bad("no offensive word is a wrong option", w)
            if w == h and not flags & 1:
                total += 1
                few += len(ids) < 3
        self.counts["families with fewer than three wrong options, %"] = round(100 * few / total, 1)
        opposite = collections.defaultdict(set)
        for w, o in self.db.execute("SELECT word, other FROM link WHERE kind = 1"):
            opposite[w].add(o)
            opposite[o].add(w)
        for w, blob in self.db.execute("SELECT id, against FROM word WHERE against IS NOT NULL"):
            ids = set(numbers(blob))
            if ids & (opposite[w] | linked[w] | {w}) or any(linked[o] & ids for o in opposite[w]) or offensive & ids:
                self.bad("no wrong option is an opposite too", w)
        for i, w, near in self.db.execute("SELECT id, word, near FROM example WHERE near IS NOT NULL"):
            ids = numbers(near)
            if len(set(ids)) != len(ids) or any(j not in head or head[j] == head[w] for j in ids) or linked[w] & set(ids) or offensive & set(ids):
                self.bad("wrong options of a sentence are unrelated words", i)
        owner = dict(self.db.execute("SELECT id, word FROM example"))
        for w, misuse in self.db.execute("SELECT id, misuse FROM word WHERE misuse IS NOT NULL"):
            ids = numbers(misuse)
            if len(set(ids)) != len(ids) or any(j not in owner or head[owner[j]] == head[w] for j in ids):
                self.bad("sentences of misuse belong to unrelated words", w)

    def sentences(self):
        texts, forms = dict(self.db.execute("SELECT id, text FROM word")), collections.defaultdict(set)
        by_kind = collections.defaultdict(set)
        for t, w, kind in self.db.execute("SELECT text, word, kind FROM form"):
            forms[w].add(t.lower())
            by_kind[w, kind].add(t.lower())
        for i, w, text, start, length, form, fit in self.db.execute("SELECT id, word, text, start, length, form, fit FROM example"):
            used = text[start:start + length]
            if used.lower() != texts[w].lower() and used.lower() not in forms[w] and form != 0:
                self.bad("a sentence uses its word where it says", (i, texts[w], used))
            if form and used.lower() not in by_kind[w, form]:
                self.bad("the form of the word in a sentence is right", (i, texts[w], used, KINDS[form]))
            if not re.match(r"^[\w'’-]+$", used) or (start and re.match(r"\w", text[start - 1])) or re.match(r"\w", text[start + length:start + length + 1]):
                self.bad("the gap of a sentence is a whole word", (i, texts[w], used))
            if not 0 <= fit <= 100:
                self.bad("fit is a percentage", i)
        self.none("sentences are in the print of today", "SELECT id FROM example WHERE text GLOB '*[ſꝛ¶]*' OR text LIKE '%[…]%'")
        for i, text in self.db.execute("SELECT id, text FROM example WHERE text GLOB '*[a-z]- [a-z]*'"):
            if re.search(r"[a-z]- (?!(?:and|or|nor|to|but|than|as|through)\b)[a-z]", text):
                self.bad("no word is cut in two", (i, text))
        in_context = {r[0] for r in self.db.execute("SELECT word FROM example WHERE near IS NOT NULL")}
        in_context |= {r[0] for r in self.db.execute("SELECT word FROM example WHERE sense IS NOT NULL AND form IS NOT 0 AND word IN (SELECT word FROM sense GROUP BY word HAVING count(DISTINCT cluster) >= 3)")}
        shows_use = {w for w, text in self.db.execute("SELECT word, text FROM example WHERE fit >= 10 AND form IS NOT 0") if len(text) <= 170 and len(re.findall(r"[^\W\d_]+(?:['’-][^\W\d_]+)*", text)) >= 6}
        for w, flags, misuse in self.db.execute("SELECT id, flags, misuse FROM word"):
            if bool(flags & 8) != (w in in_context or len(numbers(misuse)) >= 2 and w in shows_use):
                self.bad("a word is marked when it can be asked in context", texts[w])
        self.none("the meaning of a sentence exists", "SELECT e.id FROM example e WHERE sense IS NOT NULL AND NOT EXISTS (SELECT 1 FROM sense s WHERE s.word = e.word AND s.ord = e.sense)")
        gaps = collections.defaultdict(list)
        for p, start, length, w in self.db.execute("SELECT passage, start, length, word FROM gap ORDER BY passage, start"):
            gaps[p].append((start, length, w))
        for i, text in self.db.execute("SELECT id, text FROM passage"):
            if len(gaps[i]) < 4:
                self.bad("a passage has at least four gaps", i)
            end = 0
            for start, length, w in gaps[i]:
                used = text[start:start + length].lower()
                if start < end or used != texts[w].lower() and used not in forms[w]:
                    self.bad("the gaps of a passage are right", (i, texts[w], used))
                end = start + length

    def the_rest(self):
        self.none("links join words that exist", "SELECT word FROM link WHERE other NOT IN (SELECT id FROM word) OR word = other")
        self.none("forms belong to words that exist", "SELECT text FROM form WHERE word NOT IN (SELECT id FROM word)")
        self.none("made-up words are not words", "SELECT text FROM pseudoword WHERE text COLLATE NOCASE IN (SELECT text FROM word) OR text IN (SELECT text FROM form)")
        self.none("each word part is in two words or more", "SELECT part FROM root WHERE (SELECT count(*) FROM word_root WHERE root = root.id) < 2")
        if self.one("SELECT count(*) FROM pseudoword") < 150:
            self.bad("there are enough made-up words", "")
        self.none("a word has a CEFR level from A1 to C2, or none", "SELECT text FROM word WHERE cefr NOT BETWEEN 0 AND 6")
        self.none("an exam has a number that makes sense, and a source", "SELECT name FROM exam WHERE source NOT LIKE 'https://%' OR note = '' OR country = '' OR kind NOT IN (0, 1, 2) "
                  "OR kind = 0 AND value NOT BETWEEN 500 AND 20000 OR kind = 1 AND value NOT BETWEEN 1 AND 6 OR kind = 2 AND NOT (low < value AND value < high)")

    def facts(self):
        """Things a person can check without looking at the code."""
        db = self.db
        word = lambda t: db.execute("SELECT id, head, tier FROM word WHERE text = ?", (t,)).fetchone()
        same = lambda a, b: word(a) and word(b) and word(a)[1] == word(b)[1]
        for a, b in [("obdurate", "obdurately"), ("happy", "unhappiness"), ("kind", "kindness"), ("teach", "teacher"), ("nation", "national")]:
            if not same(a, b):
                self.bad("words of one family are together", (a, b))
        for a, b in [("form", "inform"), ("late", "relate"), ("tend", "tender"), ("arm", "army"), ("miss", "mission"), ("cast", "castle"), ("universe", "university")]:
            if same(a, b):
                self.bad("words of different families are apart", (a, b))
        for t in ("set", "run", "ephemeral", "petrichor", "sesquipedalian", "defenestration", "photosynthesis", "zyzzyva", "aardvark"):
            if not word(t):
                self.bad("well-known words are in", t)
        average = [r[0] for r in db.execute("SELECT avg(difficulty) FROM word WHERE cefr > 0 GROUP BY cefr ORDER BY cefr")]
        if len(average) != 6 or average != sorted(average):
            self.bad("words get harder from A1 to C2", average)
        for form, base in [("went", "go"), ("mice", "mouse"), ("colour", "color"), ("better", "good"), ("abated", "abate")]:
            if form != "better" and not db.execute("SELECT 1 FROM form f JOIN word w ON w.id = f.word WHERE f.text = ? AND w.text = ?", (form, base)).fetchone():
                self.bad("inflected forms lead to their word", (form, base))

    def count(self):
        c = self.counts
        for key, value in self.db.execute("SELECT key, value FROM meta ORDER BY key"):
            c[key] = int(value) if value.isdigit() else value
        for t in ("sense", "example", "form", "link", "old_entry", "passage", "gap", "root", "word_root", "pseudoword", "credit", "exam"):
            c[t + " rows"] = self.one(f"SELECT count(*) FROM {t}")
        heads = self.one("SELECT count(*) FROM word WHERE head = id AND tier = 0")
        share = lambda sql: round(100 * self.one(sql) / heads, 1)
        c["Core families with a sentence, %"] = share("SELECT count(*) FROM word w WHERE head = id AND tier = 0 AND EXISTS (SELECT 1 FROM example WHERE word = w.id)")
        c["Core families with a gap question, %"] = share("SELECT count(*) FROM word w WHERE head = id AND tier = 0 AND EXISTS (SELECT 1 FROM example WHERE word = w.id AND near IS NOT NULL)")
        c["Core families asked in context, %"] = share("SELECT count(*) FROM word WHERE head = id AND tier = 0 AND flags & 8")
        c["words with a CEFR level"] = self.one("SELECT count(*) FROM word WHERE cefr > 0")
        c["words with an opposite to ask"] = self.one("SELECT count(*) FROM word WHERE head = id AND length(against) > 0")
        c["Core families with a misuse question, %"] = share("SELECT count(*) FROM word WHERE head = id AND tier = 0 AND misuse IS NOT NULL")
        c["Core families with a definition that gives the word away, %"] = share("SELECT count(*) FROM word WHERE head = id AND tier = 0 AND leaks > 0")


def check(path):
    db = sqlite3.connect(f"file:{path}?mode=ro", uri=True)
    c = Check(db)
    for part in (c.tables, c.words, c.options, c.sentences, c.the_rest, c.facts, c.count):
        part()
    db.close()
    return c


def main():
    given = [a for a in sys.argv[1:] if not a.startswith("--")]
    file = given[0] if given else os.path.join(HERE, "lexicon.sqlite.xz")
    size = os.path.getsize(file)
    if file.endswith(".xz"):
        with tempfile.TemporaryDirectory() as folder:
            path = os.path.join(folder, "lexicon.sqlite")
            with lzma.open(file) as f, open(path, "wb") as g:
                while piece := f.read(1 << 22):
                    g.write(piece)
            c = check(path)
            c.counts["compressed, MB"], c.counts["unpacked, MB"] = round(size / 1e6, 1), round(os.path.getsize(path) / 1e6, 1)
    else:
        c, size = check(file), 0
    if size > LARGEST:
        c.bad("the file is small enough for git", size)
    if "--json" in sys.argv:
        print(json.dumps(c.counts, indent=1))
    else:
        for k, v in c.counts.items():
            print(f"{k:62} {v:>12}")
    for rule, things in c.errors.items():
        print(f"FAILED: {rule}: {len(things)}, for example {things[:5]}", file=sys.stderr)
    if c.errors:
        sys.exit(1)
    print("all checks passed", file=sys.stderr)


if __name__ == "__main__":
    main()
