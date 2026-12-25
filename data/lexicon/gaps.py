"""Wrong options for tests in context.

Fill the gap: words of the same kind whose meaning has nothing to do with the sentence.
Right use: sentences of other words into which this word does not fit.
"""
import collections

import numpy as np

from .books import WORD
from .headwords import KINDS

GAP_WORDS = 5
MISUSES = 4


def form_of_gap(text, start, length, w, forms):
    """Which inflected form of w stands in the sentence: a kind, or None for the word itself."""
    t = text[start:start + length]
    if t.lower() == w.lower():
        return None
    for kind in ("plural", "past", "participle", "ing", "present", "comparative", "superlative"):
        if t.lower() in (f.lower() for f in forms.get(kind, [])):
            return kind
    return "variant"


def usable(text, fit, kind):
    return fit >= 0.2 and kind != "variant" and len(WORD.findall(text)) >= 8


class ContextOptions:
    def __init__(self, options, vectors, forms, difficulty, head_of, seed=5):
        self.o, self.vectors, self.forms, self.difficulty, self.head_of = options, vectors, forms, difficulty, head_of
        self.rng = np.random.default_rng(seed)
        self.has = {}
        for pos, t in options.tables.items():
            for kind in KINDS[1:]:
                self.has[pos, kind] = np.array([kind in forms.get(w, {}) for w in t["words"]])

    def for_sentences(self, items):
        """items: [(w, pos, sentence without the word, kind)]. Returns a list of wrong words per item."""
        out = [[] for _ in items]
        groups = collections.defaultdict(list)
        for i, (w, pos, _, _) in enumerate(items):
            if pos in self.o.tables:
                groups[pos].append(i)
        for pos, ids in groups.items():
            t = self.o.tables[pos]
            base = t["clean"] & t["plain"]
            for k in range(0, len(ids), 256):
                part = ids[k:k + 256]
                s = self.vectors.of([items[i][2] for i in part])
                near = t["vectors"] @ s.T
                for j, i in enumerate(part):
                    w, _, _, kind = items[i]
                    fits = base & (near[:, j] < 0.13) & (np.abs(t["difficulty"] - self.difficulty[w]) < 1.3)
                    if kind:
                        fits &= self.has[pos, kind]
                    rows = np.nonzero(fits)[0]
                    if len(rows) < GAP_WORDS:
                        continue
                    related, chosen = self.o.related(w), []
                    for r in self.rng.permutation(len(rows))[:40]:
                        c = t["words"][rows[r]]
                        if c in related or any(self.head_of[c] == self.head_of[x] for x in chosen) or self.head_of[c] == self.head_of[w]:
                            continue
                        if float((self.vectors.of([x["gloss"] for x in self.o.senses.all[c]]) @ s[j]).max()) > 0.2:
                            continue  # some other meaning of the word may fit the sentence
                        chosen.append(c)
                        if len(chosen) == GAP_WORDS:
                            break
                    out[i] = chosen
        return out

    def misuses(self, words, sentences):
        """For each word, sentences written for other words where it makes no sense.

        sentences: [(owner, text, pos, sentence without the word, kind, fit)]. Returns {word: [(owner, text)]}."""
        out = {}
        by_pos = collections.defaultdict(list)
        for x in sentences:
            by_pos[x[2]].append(x)
        for pos, xs in by_pos.items():
            ws = [w for w in words if self.o.sense[w] is not None and self.o.kind(w) == pos]
            if not ws or len(xs) < 50:
                continue
            v = self.vectors.of([x[3] for x in xs])
            b = np.array([self.difficulty[x[0]] for x in xs], dtype=np.float32)
            kinds = np.array([KINDS.index(x[4]) if x[4] else 0 for x in xs])
            for k in range(0, len(ws), 256):
                part = ws[k:k + 256]
                near = v @ self.vectors.of([self.o.senses.all[w][self.o.sense[w]]["gloss"] for w in part]).T
                for j, w in enumerate(part):
                    mine = {0} | {KINDS.index(f) for f in self.forms.get(w, {}) if f != "variant"}
                    ok = (near[:, j] < 0.08) & np.isin(kinds, list(mine)) & (b < self.difficulty[w] + 0.8)
                    rows = np.nonzero(ok)[0]
                    if len(rows) < MISUSES:
                        continue
                    related, chosen, owners = self.o.related(w), [], set()
                    senses = self.vectors.of([x["gloss"] for x in self.o.senses.all[w]])
                    for r in self.rng.integers(0, len(rows), 30):
                        x = xs[rows[r]]
                        if x[0] in related or x[0] in owners or self.head_of[x[0]] == self.head_of[w] or float((senses @ v[rows[r]]).max()) > 0.2:
                            continue
                        owners.add(x[0])
                        chosen.append((x[0], x[1]))
                        if len(chosen) == MISUSES:
                            break
                    out[w] = chosen
        return out
