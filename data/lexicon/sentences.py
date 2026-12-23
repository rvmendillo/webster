"""Chooses example sentences: those the dictionaries attach to a meaning first, then sentences from public-domain books.

A sentence for a gap test must hold enough context to point at the missing word. That is measured by comparing the
sentence without the word with the definition.
"""
import collections
import gzip
import heapq
import json
import re

import numpy as np

from .books import ARCHAIC, WORD
from .senses import tidy

FREE_BEFORE = 1931  # books published before this year are in the public domain in the United States
PER_HEAD = 3
LONGEST = 210
AUTHOR_LEAD = re.compile(r"^(?:[A-Z][a-z]*\. )?[A-Z][a-z]+\. (?=[A-Z])")
SUBLABEL = re.compile(r"\([A-Z][a-zö]+\.\)|\b(?:Syn|Note|See|Cf|Obs)\b\.?|\b(?:adj|adv|v\. t|v\. i|n)\.$")


def find_word(text, w, forms):
    """(start, length) of the first use of w, or of one of its forms, in a sentence."""
    low = w.lower()
    for m in WORD.finditer(text):
        t = m.group()
        if t == w or t.lower() == low or forms.get(t) == w or forms.get(t.lower()) == w:
            return m.start(), len(t)
    return None


def fix(text):
    text = " ".join(text.split()).replace("’", "'").replace("‘", "'")
    text = re.sub(r"\s+([,.;:!?])", r"\1", text)
    return text


def good(text):
    """A complete, clean sentence of a useful length."""
    if not 25 <= len(text) <= LONGEST or re.search(r"[\[\]{}<>|=*_#~^\\@]|\.\.\.|…|https?:", text):
        return False
    return len(WORD.findall(text)) >= 5


def stands_alone(text, start, length, w):
    """False for a piece of a longer word ("sé|ance|") and for a name that is spelled like the word ("La Toupe")."""
    before, after = text[:start], text[start + length:]
    if before[-1:].isalpha() or after[:1].isalpha():
        return False
    lead = before.rstrip(" \"'“‘(—-")
    return not (w.islower() and text[start].isupper() and lead and lead[-1] not in ".!?:")


def gap(text, start, length):
    return (text[:start] + "…" + text[start + length:]).strip()


class Sentences:
    def __init__(self, pool, senses, forms, vectors, spellings):
        self.pool, self.senses, self.forms, self.vectors, self.spellings = pool, senses, forms, vectors, spellings

    def attached(self, w):
        """Sentences that a dictionary gives for one meaning: [(sense index, text, start, length, source, credit)]."""
        out, seen = [], set()
        senses = self.senses.all[w]
        for i, s in enumerate(senses):
            for x in s["examples"]:
                if s["src"] == "oewn":
                    text, credit = x, ""
                elif s["src"] == "wiktionary":
                    text, kind, year, _, _, ref = x
                    if kind != "example" and not (year and year < FREE_BEFORE):
                        continue
                    credit = short_reference(ref) if kind != "example" else ""
                else:
                    text, credit = x if isinstance(x, (list, tuple)) else (x, "")
                    if SUBLABEL.search(text):
                        continue
                    text = AUTHOR_LEAD.sub("", text)
                text = fix(text)
                at = find_word(text, w, self.forms)
                if at is None or text in seen or len(text) > LONGEST or len(WORD.findall(text)) < 3:
                    continue
                seen.add(text)
                out.append((i, text, at[0], at[1], s["src"], credit))
        return out

    def from_wiktionary(self, w):
        """Wiktionary's sentences for a word whose meanings come from WordNet: [(Wiktionary definition, text, start, length, credit)]."""
        out = []
        if not any(s["src"] == "oewn" for s in self.senses.all[w]):
            return out
        for spelling in self.spellings[w]:
            for e in self.pool.wikt.get(spelling, []):
                for s in e["s"]:
                    if set(s["t"]) & {"obsolete", "archaic"}:
                        continue
                    for text, kind, year, _, _, ref in s.get("e", []):
                        if kind != "example" and not (year and year < FREE_BEFORE):
                            continue
                        text = fix(text)
                        at = find_word(text, w, self.forms)
                        if at and good(text):
                            out.append((tidy(s["g"]), e["p"], text, at[0], at[1], short_reference(ref) if kind != "example" else ""))
        return out[:12]


def short_reference(ref):
    """"1921, Ben Travers, chapter 5, in A Cuckoo in the Nest, …" gives "Ben Travers, A Cuckoo in the Nest, 1921"."""
    parts = [p.strip() for p in re.sub(r"\[[^\]]*\]|…", "", ref).split(",")]
    m = re.match(r"^(?:c\.|a\.|p\.|circa)?\s*(\d{4})", parts[0]) if parts else None
    if not m or len(parts) < 2:
        return ""
    year, author = m.group(1), re.sub(r"\s*\([^)]*\)", "", parts[1])
    title = next((p for p in parts[2:] if p and p[0].isupper() and not re.match(r"^(?:Chapter|Act|Canto|Book|Volume|London|New York|page|Letter|Part)\b", p, re.I)), "")
    title = re.sub(r"^in\s+", "", next((p for p in parts[2:] if p.startswith("in ")), title)).split(":")[0].strip("“” ")
    if not re.match(r"^[A-Z]", author) or len(author) > 40:
        return ""
    return ", ".join(x for x in (author, title[:60], year) if x)


def from_books(files, wanted, most, skip=frozenset()):
    """The most readable book sentences per word: {word: [(score, book id, text, start, length)]}. wanted: {word: how many}; skip: books to leave out."""
    best = collections.defaultdict(list)
    passages = []
    for path in files:
        with gzip.open(path, "rt", encoding="utf-8") as f:
            for line in f:
                head, items = json.loads(line)
                if not head:
                    if items[1] not in skip:
                        passages.append(items)
                    continue
                n = wanted.get(head, 0)
                if not n:
                    continue
                heap = best[head]
                for item in items:
                    item = tuple(item)
                    if item[1] in skip:
                        continue
                    if len(heap) < most:
                        heapq.heappush(heap, item)
                    elif item > heap[0]:
                        heapq.heappushpop(heap, item)
                    else:
                        break  # they are sorted, best first
    out = {}
    for head, heap in best.items():
        seen, kept = set(), []
        for item in sorted(heap, reverse=True):
            key = item[2][:40]
            if key not in seen and sum(1 for k in kept if k[1] == item[1]) < 2:
                seen.add(key)
                kept.append(item)
        out[head] = kept[: wanted[head]]
    return out, passages


def plain(text):
    """No grammar from another age: "thou hast"."""
    return not any(w.lower() in ARCHAIC for w in WORD.findall(text))


def choose(senses, options, attached, wiktionary, books, book_name, vectors):
    """Picks the sentences of one word: [(sense or None, text, start, length, source, credit, how well the context points at the word)]."""
    test = options[0]
    out, texts = [], set()
    main = vectors.of([senses[test]["gloss"]])[0] if test is not None else None

    def add(sense, text, start, length, source, credit):
        if text in texts:
            return
        texts.add(text)
        g = senses[sense]["gloss"] if sense is not None else None
        v = vectors.of([gap(text, start, length)])[0]
        fit = float(v @ (vectors.of([g])[0] if g else main)) if main is not None else 0.0
        out.append([sense, text, start, length, source, credit, fit])

    for item in attached:
        add(*item)
    if wiktionary and senses:
        table = vectors.of([s["gloss"] for s in senses])
        for gloss, pos, text, start, length, credit in wiktionary:
            alike = table @ vectors.of([gloss])[0]
            for i, s in enumerate(senses):
                if s["pos"] != pos:
                    alike[i] = 0
            i = int(alike.argmax())
            add(i if alike[i] >= 0.55 else None, text, start, length, "wiktionary", credit)
    for score, book, text, start, length in books:
        add(None, text, start, length, "gutenberg", book_name(book))
        if out and out[-1][4] == "gutenberg":
            out[-1][6] += 0.02 * max(-4.0, score)
    return out


def trim(found, test, most_main=4, most_other=2, most=7):
    """Keeps a few sentences for the tested meaning, one or two for each other meaning, and the best from books."""
    by_sense = collections.defaultdict(list)
    for x in found:
        by_sense[x[0]].append(x)
    long_enough = lambda x: len(WORD.findall(x[1])) >= 7
    keep = []
    for sense, items in by_sense.items():
        if sense is None:
            continue
        items.sort(key=lambda x: (not plain(x[1]), not long_enough(x), -x[6]))
        keep += items[: most_main if sense == test else most_other]
    keep.sort(key=lambda x: (x[0] != test, x[0]))
    keep = keep[:most]
    usable = sum(1 for x in keep if x[0] == test and long_enough(x) and x[6] > 0.2 and plain(x[1]))
    free = sorted(by_sense.get(None, []), key=lambda x: (not plain(x[1]), -x[6]))
    keep += free[: max(1, PER_HEAD - usable) if usable < PER_HEAD else 0]
    return keep
