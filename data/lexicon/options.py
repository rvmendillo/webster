"""Chooses, for each word, the definition to test and wrong options that are close enough to be tempting and far enough to be wrong.

Two rules keep a question fair. The definition must not give the word away ("a waterfall is water that falls"), and no
wrong option may also be right. The second is checked on meaning, not only on lists of synonyms.
"""
import collections
import multiprocessing
import os
import re

import numpy as np

from .text import STOP, tokens

LOW, HIGH = 0.14, 0.44  # how alike a wrong option's definition may be to the right one
SAME = 0.50  # definitions this alike could both be right
PER_WORD = 9
DEAD = {"obsolete", "archaic"}


def own_piece(gloss, w, head_of, forms):
    """The word in a definition that gives w away: w itself, a relative, or a part of it. None when there is none."""
    low = w.lower()
    family = head_of.get(w, w)
    for t in tokens(gloss):
        if t in STOP and t != low:
            continue
        for x in (t, forms.get(t, t)):
            if x == low or x == w or head_of.get(x) == family:
                return t
        if len(t) >= 4 and (t in low or low in t and len(low) >= 4):
            return t
        k = len(os.path.commonprefix([t, low]))
        if k >= 5 and k >= 0.65 * min(len(t), len(low)):
            return t
        for piece in re.split(r"[-']", t):
            if len(piece) >= 4 and piece not in STOP and piece in low:
                return t
    return None


def cut_length(gloss, longest=150):
    """How much of a long definition a test shows."""
    if len(gloss) <= 90:
        return len(gloss)
    for mark in ("; ", " – ", ": "):
        at = gloss.find(mark)
        if at > 0 and len(gloss[:at].split()) >= 4 and at <= longest:
            return at
    if len(gloss) <= longest:
        return len(gloss)
    for mark in (", ", " (", " "):
        at = gloss.rfind(mark, 60, longest)
        if at > 0:
            return at
    return longest


class Options:
    def __init__(self, senses, head_of, forms, vectors, difficulty, synsets, blocked, picked=None):
        """blocked: words that never appear as an option (offensive ones). picked: the result of an earlier choice of senses."""
        self.senses, self.head_of, self.forms, self.vectors, self.difficulty = senses, head_of, forms, vectors, difficulty
        self.synsets, self.blocked = synsets, blocked
        self.sense, self.leak = picked or ({}, {})
        for w in head_of if not picked else ():
            self.pick(w)
        lemma = collections.defaultdict(set)
        for w, all_senses in senses.all.items():
            for s in all_senses:
                if s["synset"]:
                    lemma[s["synset"]].add(w)
        self.lemmas = lemma

    def pick(self, w):
        """Sets the sense to test, and the piece of its definition that gives the word away, if every definition has one."""
        best = None
        for i, s in enumerate(self.senses.all[w][:8]):
            g = s["gloss"]
            piece = own_piece(g[:cut_length(g)], w, self.head_of, self.forms)
            words = len(g.split())
            bad = 2 * bool(set(s["tags"]) & DEAD) + (words == 1 and len(g) < 4) + 3 * g.startswith(("Used ", "used ")) * (words > 25)
            same_kind = s["pos"] == self.senses.all[w][0]["pos"]
            key = (bad + (piece is not None) * 1.5 + (not same_kind) * 1.0 + 0.45 * i, i)
            if best is None or key < best[0]:
                best = (key, i, piece)
        self.sense[w], self.leak[w] = (best[1], best[2]) if best else (None, None)

    def related(self, w):
        """Every word a dictionary links to w closely enough to make it a doubtful wrong option."""
        out = {w}
        for s in self.senses.all[w]:
            out |= s["syns"]
            if s["synset"]:
                out |= self.lemmas[s["synset"]]
                for kind, t in self.synsets[s["synset"]]["relations"]:
                    if kind in ("similar", "also", "hypernym", "hyponym", "entails", "causes", "attribute"):
                        out |= self.lemmas.get(t, set())
        return out

    def prepare(self, words):
        """Tables for the search, one per part of speech, with one row per word that may be an option."""
        rows = collections.defaultdict(list)
        for w in sorted(words):
            if self.sense[w] is not None and w not in self.blocked:
                rows[self.kind(w)].append(w)
        self.tables = {}
        for pos, ws in rows.items():
            gloss = [self.senses.all[w][self.sense[w]]["gloss"] for w in ws]
            self.tables[pos] = {
                "words": ws,
                "vectors": self.vectors.of(gloss),
                "difficulty": np.array([self.difficulty[w] for w in ws], dtype=np.float32),
                "size": np.log(np.array([max(8, min(150, len(g))) for g in gloss], dtype=np.float32)),
                "clean": np.array([self.leak[w] is None for w in ws]),
                "plain": np.array([self.head_of[w] == w for w in ws]),
                "sharing": {},
            }

    def kind(self, w):
        return self.senses.all[w][self.sense[w]]["pos"]

    def sharing(self, table, piece):
        """Which rows have the piece in their spelling."""
        if piece not in table["sharing"]:
            table["sharing"][piece] = np.array([piece in w.lower() for w in table["words"]])
        return table["sharing"][piece]

    def find(self, words, rng):
        """{word: up to PER_WORD wrong options, the most tempting first} for words of one part of speech."""
        table = self.tables[self.kind(words[0])]
        glosses = [self.senses.all[w][self.sense[w]]["gloss"] for w in words]
        g = self.vectors.of(glosses)
        alike = table["vectors"] @ g.T
        return {w: self.choose(w, glosses[k], g[k], table, alike[:, k], rng) for k, w in enumerate(words)}

    def choose(self, w, gloss, g, table, near, rng):
        gap = np.abs(table["difficulty"] - self.difficulty[w])
        piece = self.leak[w]
        if piece is None:
            ratio = np.abs(table["size"] - np.log(max(8, min(150, len(gloss)))))
            fits = (near > LOW) & (near < HIGH) & (gap < 1.6) & (ratio < 1.0) & table["clean"] & table["plain"]
            if fits.sum() < 40:
                fits = (near > 0.0) & (near < HIGH) & (gap < 3) & (ratio < 1.6) & table["clean"]
            score = near - 0.06 * gap - 0.05 * ratio
        else:
            low = w.lower()
            shared = max((p for p in re.split(r"[-']", piece) if len(p) >= 4 and p in low), key=len, default=os.path.commonprefix([piece, low]))
            if len(shared) < 4:
                return []
            fits = self.sharing(table, shared) & (near < 0.62)
            score = near - 0.05 * gap
        picks = np.nonzero(fits)[0]
        order = score[picks] + rng.random(len(picks)) * 0.12
        picks = picks[np.argsort(-order)][:60]
        if not len(picks):
            return []
        related = self.related(w)
        mine = self.vectors.of([x["gloss"] for x in self.senses.all[w]])
        limit = SAME if piece is None else 0.62
        out, chosen = [], []
        for row in picks:
            c = table["words"][row]
            if c in related or self.head_of[c] == self.head_of[w] or any(self.head_of[c] == self.head_of[x] for x in out):
                continue
            v = table["vectors"][row]
            if float((mine @ v).max()) > limit or float((self.vectors.of([x["gloss"] for x in self.senses.all[c]]) @ g).max()) > limit:
                continue
            if chosen and float((np.stack(chosen) @ v).max()) > 0.6:
                continue  # two wrong options that say the same rule each other out
            out.append(c)
            chosen.append(v)
            if len(out) == PER_WORD:
                break
        return out


_shared = {}


def _work(chunk):
    return _shared["options"].find(chunk[1], np.random.default_rng(chunk[0]))


def find_all(options, words, workers=4, size=128):
    """{word: wrong options} for all words, on several processes that share the tables."""
    by_kind = collections.defaultdict(list)
    for w in sorted(words):
        if options.sense[w] is not None and options.kind(w) in options.tables:
            by_kind[options.kind(w)].append(w)
    chunks = [ws[k:k + size] for ws in by_kind.values() for k in range(0, len(ws), size)]
    _shared["options"] = options
    out = {}
    with multiprocessing.get_context("fork").Pool(workers) as pool:
        for part in pool.imap_unordered(_work, list(enumerate(chunks))):
            out.update(part)
    return out
