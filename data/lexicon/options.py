"""Chooses, for each word, the definition to test and wrong options that are close enough to be tempting and far enough to be wrong.

Two rules keep a question fair. The definition must not give the word away ("a waterfall is water that falls"), and no
wrong option may also be right. The second is checked on meaning, not only on lists of synonyms.
"""
import collections
import multiprocessing
import re

import numpy as np

from .text import FRAME, STOP, tokens

LOW, HIGH = 0.14, 0.44  # how alike a wrong option's definition may be to the right one
SAME = 0.50  # definitions this alike could both be right
PER_WORD = 9
DEAD = {"obsolete", "archaic"}
CLEAN, SHARED, MASKED = 0, 1, 2


def start_within(a, b):
    """The longest start of a that is found anywhere in b."""
    k = next((k for k in range(len(a), 0, -1) if a[:k] in b), 0)
    return a[:k]


def shared_piece(t, w, words):
    """The piece of spelling by which a word t in a definition points at w, or ""."""
    low = w.lower()
    if len(t) >= 4 and t in low:
        return t
    if len(low) >= 4 and low in t:
        return low
    if len(t) == 3 and (low.startswith(t) and low[3:].lstrip("-") in words or low.endswith(t) and low[:-3].rstrip("-") in words):
        return t  # "tea" and "pot" in "teapot", but not "art" in "party"
    for part in [low] + [x for x in low.split("-") if x != low]:
        piece = max(start_within(t, part), start_within(part, t), key=len)
        if len(piece) >= 5 and len(piece) >= 0.65 * min(len(t), len(part)):
            return piece  # "improving" and "self-improvement", "Christianity" and "dechristianize"
    return max((x for x in re.split(r"[-']", t) if len(x) >= 4 and x not in STOP and x in low), key=len, default="")


def own_pieces(gloss, w, head_of, forms):
    """The words in a definition that give w away, each with the piece they share with it: w itself, a relative, or a part of it."""
    low, family, out = w.lower(), head_of.get(w, w), []
    for t in tokens(gloss):
        if t in STOP and t != low:
            continue
        base = forms.get(t, t)
        piece = shared_piece(t, w, head_of) or shared_piece(base.lower(), w, head_of)
        if not piece and any(x == w or head_of.get(x) == family for x in (t, base)):
            piece = t  # a relative that looks different: "went" for "go"
        if piece:
            out.append((t, piece))
    return out


def own_piece(gloss, w, head_of, forms):
    return next((t for t, _ in own_pieces(gloss, w, head_of, forms)), None)


def hidden(brief, w, head_of, forms):
    """(the words of a definition that a test must hide, how many telling words are left)"""
    own = {t for t, _ in own_pieces(brief, w, head_of, forms)}
    return own, len({t for t in tokens(brief) if len(t) > 1 and t not in FRAME and t not in own})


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
        self.lemmas = collections.defaultdict(set)
        self.named_by = collections.defaultdict(set)  # the words that give this one as a synonym
        self.opposed_by = collections.defaultdict(set)  # and as an opposite
        for w, all_senses in senses.all.items():
            for s in all_senses:
                if s["synset"]:
                    self.lemmas[s["synset"]].add(w)
                for x in s["syns"]:
                    self.named_by[self.word(x)].add(w)
                for x in s["ants"]:
                    self.opposed_by[self.word(x)].add(w)

    def word(self, spelling):
        return spelling if spelling in self.head_of else self.forms.get(spelling, spelling)

    def pick(self, w):
        """Sets the meaning to test, and the piece of its definition that gives the word away, if there is one.

        That is the main meaning, unless hardly anything is left of its definition without the words that must be hidden, and
        a meaning close to it or one that people really use has a better definition: never the slime called "mother"."""
        best, main = None, self.senses.all[w][0] if self.senses.all[w] else None
        for i, s in enumerate(self.senses.all[w][:8]):
            g = s["gloss"]
            brief, words = g[:cut_length(g)], len(g.split())
            own, left = hidden(brief, w, self.head_of, self.forms)
            cost = 0.45 * i + 0.3 * (s["pos"] != main["pos"]) + 2 * bool(set(s["tags"]) & DEAD) + (words == 1 and len(g) < 4) + 3 * g.startswith(("Used ", "used ")) * (words > 25)
            cost += 0 if not own else (2.0, 1.2)[left] if left < 2 else 0.4
            if s["cluster"] != main["cluster"] and not (s["count"] >= 2 and 3 * s["count"] >= main["count"]):
                cost += 1.0
            if best is None or cost < best[0]:
                best = (cost, i, own_piece(brief, w, self.head_of, self.forms))
        self.sense[w], self.leak[w] = (best[1], best[2]) if best else (None, None)

    def related(self, w):
        """Every word a dictionary links to w closely enough to make it a doubtful wrong option."""
        out = {w} | self.named_by[w]
        for s in self.senses.all[w]:
            out |= {self.word(x) for x in s["syns"]}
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
        """{word: (up to PER_WORD wrong options, the most tempting first; how the definition gives the word away)} for words of one part of speech.

        CLEAN: it does not. SHARED: the wrong options are spelled with the same piece ("waterfall", "watermill"), so it helps nobody.
        MASKED: the piece must be hidden, and the wrong options are words whose definitions need the same."""
        table = self.tables[self.kind(words[0])]
        glosses = [self.senses.all[w][self.sense[w]]["gloss"] for w in words]
        g = self.vectors.of(glosses)
        alike = table["vectors"] @ g.T
        out = {}
        for k, w in enumerate(words):
            how = CLEAN if self.leak[w] is None else SHARED
            found = self.choose(w, glosses[k], g[k], table, alike[:, k], rng, how)
            if how == SHARED and len(found) < 3:
                how = MASKED
                found = self.choose(w, glosses[k], g[k], table, alike[:, k], rng, how)
            out[w] = found, how
        return out

    def choose(self, w, gloss, g, table, near, rng, how):
        gap = np.abs(table["difficulty"] - self.difficulty[w])
        if how != SHARED:
            ratio = np.abs(table["size"] - np.log(max(8, min(150, len(gloss)))))
            same = table["clean"] if how == CLEAN else ~table["clean"]
            fits = (near > LOW) & (near < HIGH) & (gap < 1.6) & (ratio < 1.0) & same & table["plain"]
            if fits.sum() < 40:
                fits = (near > 0.0) & (near < HIGH) & (gap < 3) & (ratio < 1.6) & same
            score = near - 0.06 * gap - 0.05 * ratio
        else:
            low, fits = w.lower(), np.zeros(len(near), dtype=bool)
            for piece in dict.fromkeys(piece for _, piece in own_pieces(gloss, w, self.head_of, self.forms)):
                if len(piece) >= 3 and piece in low and self.sharing(table, piece).sum() > fits.sum():
                    fits = self.sharing(table, piece)  # the piece that most other words have too
            fits = fits & (near < 0.62)
            score = near - 0.05 * gap
        picks = np.nonzero(fits)[0]
        order = score[picks] + rng.random(len(picks)) * 0.12
        picks = picks[np.argsort(-order)][:60]
        if not len(picks):
            return []
        related = self.related(w)
        mine = self.vectors.of([x["gloss"] for x in self.senses.all[w]])
        limit = 0.62 if how == SHARED else SAME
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


    def against(self, w, opposites, rng, most=6):
        """Wrong options for "the opposite of w": related to w, but not to any of its opposites."""
        table = self.tables[self.kind(w)]
        sense = lambda x: self.senses.all[x][self.sense[x]]["gloss"]
        near = table["vectors"] @ self.vectors.of([sense(w)])[0]
        far = (table["vectors"] @ self.vectors.of([sense(x) for x in opposites]).T).max(axis=1)
        gap = np.abs(table["difficulty"] - self.difficulty[w])
        picks = np.nonzero((near > 0.08) & (near < 0.34) & (far < 0.22) & (gap < 1.8) & table["clean"] & table["plain"])[0]
        picks = picks[np.argsort(-(near[picks] - 0.06 * gap[picks] + rng.random(len(picks)) * 0.12))][:40]
        # "undull: not dull" is an opposite of "dull-witted" that no dictionary lists; "to eliminate" is one of "to fail" in another meaning
        every = {x for x in (self.word(y) for s in self.senses.all[w] for y in s["ants"]) if x in self.head_of} | self.opposed_by[w]
        taken = set().union(self.related(w), *(self.related(x) for x in {*opposites, *every}), *(x["ants"] for y in self.related(w) if y in self.head_of for x in self.senses.all[y]))
        words, ends, out = {w, *opposites}, self.vectors.of([x["gloss"] for y in opposites for x in self.senses.all[y]]), []
        for row in picks:
            c = table["words"][row]
            if c in taken or any(self.head_of[c] == self.head_of[x] for x in (*words, *out)):
                continue
            if any(own_pieces(sense(c), x, self.head_of, self.forms) or own_pieces(c, x, self.head_of, self.forms) for x in words):
                continue
            if float((self.vectors.of([x["gloss"] for x in self.senses.all[c]]) @ ends.T).max()) > 0.4:
                continue
            out.append(c)
            if len(out) == most:
                break
        return out


_shared = {}


def _work(chunk):
    return _shared["options"].find(chunk[1], np.random.default_rng(chunk[0]))


def find_all(options, words, workers=4, size=128):
    """{word: (wrong options, how)} for all words, on several processes that share the tables."""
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
