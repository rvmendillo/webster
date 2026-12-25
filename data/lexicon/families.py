"""Groups words into families: a head, and the derived words whose meaning can be worked out from it.

A derived word joins the family of its base only on evidence about its main meaning: its definition names the base, or a
dictionary links the two, or the affix is fully regular. A shared spelling is never enough: "sewer" stays out of "sew".
A last check compares the definitions themselves, so that "informal" can follow "formal" but not "form".
"""
import collections
import os
import re

from .options import cut_length, own_pieces
from .text import FRAME, tokens

# How much evidence an affix needs. A: regular, B: a link or a definition that names the base, C: the definition only.
SUFFIX = {
    "ly": "A", "ness": "A", "less": "A", "able": "A", "ible": "A", "er": "A", "or": "B", "ing": "A", "ed": "A", "ish": "A", "like": "A",
    "ful": "B", "y": "B", "ment": "B", "ion": "B", "tion": "B", "sion": "B", "ation": "B", "ition": "B", "ity": "B", "ty": "B", "al": "B", "ial": "B",
    "ous": "B", "ious": "B", "eous": "B", "ive": "B", "ative": "B", "itive": "B", "ic": "B", "ical": "B", "ally": "A", "ance": "B", "ence": "B",
    "ancy": "B", "ency": "B", "cy": "B", "acy": "B", "ant": "B", "ent": "B", "ate": "C", "ary": "B", "ory": "B", "atory": "B", "ery": "C", "ry": "C",
    "ship": "B", "hood": "B", "dom": "C", "some": "C", "age": "C", "ure": "B", "ize": "B", "ise": "B", "ify": "C", "en": "C", "ist": "C", "ism": "C",
    "ian": "C", "an": "C", "ization": "B", "isation": "B", "ability": "A", "ibility": "A", "ster": "C", "eer": "C", "ee": "C", "ess": "B",
    "wise": "C", "ward": "C", "wards": "C", "th": "C", "ar": "B", "oid": "C", "esque": "C", "fication": "B", "ification": "B", "ological": "B",
    "ologist": "B", "ician": "C", "ics": "C", "let": "C", "ette": "C", "ile": "C", "id": "C", "ine": "C", "ling": "C", "s": "C", "": "C",
}
PREFIX = {
    "un": "A", "non": "A", "re": "B", "in": "B", "im": "B", "il": "B", "ir": "B", "dis": "B", "mis": "B", "over": "C", "under": "C", "out": "C",
    "pre": "C", "post": "C", "anti": "C", "semi": "C", "co": "C", "counter": "C", "de": "C", "inter": "C", "super": "C", "sub": "C", "ultra": "C",
    "self": "C", "mid": "C", "en": "C", "em": "C", "be": "C", "ex": "C", "quasi": "C", "pro": "C", "trans": "C", "hyper": "C", "a": "C", "up": "C",
    "fore": "C", "extra": "C", "intra": "C", "multi": "C", "bi": "C", "tri": "C", "uni": "C", "mal": "C", "pan": "C", "proto": "C", "pseudo": "C",
}
STRENGTH = ["linked to it", "regular", "a form of it", "defined by it", "another name for it", "made of it"]
SHORT = {"do", "go", "be", "ox"}  # the only words of two letters that build others
VERY_REGULAR = {"ly", "ness", "ally", "ability", "ibility", "un", "non", "less", "like", "able", "er", "ish", "ed", "ing"}


def read_pairs(path):
    """The pairs of words in data/apart.txt or data/same.txt."""
    with open(path, encoding="utf-8") as f:
        return {tuple(line.split()) for line in f if line.strip() and not line.startswith("#")}


def bare(part):
    return re.sub(r"\s*\(.*\)$", "", part).strip("-")


def spelling_link(word, base):
    """The affix that turns base into word by regular spelling rules, or None: ("happiness", "happy") gives ("ness", "suffix")."""
    for affix in PREFIX:
        if word == affix + base or word == affix + "-" + base:
            return affix, "prefix"
    stems = {base}
    if base.endswith("e"):
        stems.add(base[:-1])
    if base.endswith("y"):
        stems |= {base[:-1] + "i", base[:-1]}
    if base.endswith("a"):
        stems.add(base + "t")
    if base.endswith("le"):
        stems.add(base[:-2])
    if base.endswith("ble"):
        stems.add(base[:-2] + "il")
    if len(base) > 2 and base[-1] not in "aeiouwxy" and base[-2] in "aeiou":
        stems.add(base + base[-1])
    if base.endswith("te"):
        stems.add(base[:-3] if base.endswith("ate") else base[:-2])
    if base.endswith("t"):
        stems.add(base[:-1])
    if base.endswith(("nt", "nce")):
        stems.add(base[:-2] if base.endswith("nt") else base[:-3])
    if base.endswith(("d", "de")):
        stems.add(base[: -1 if base.endswith("d") else -2])
    if base.endswith("fy"):
        stems |= {base[:-1] + "ic", base[:-1] + "i"}
    for end in ("ic", "ical", "ous", "y", "ism", "ist", "ize", "al", "um", "us", "a", "is", "ia", "e", "o", "ion", "on"):
        if base.endswith(end) and len(base) - len(end) >= 4:
            stems.add(base[: -len(end)])
    best = None
    for stem in stems:
        if word.startswith(stem) and len(stem) >= 2:
            rest = word[len(stem):]
            if rest in SUFFIX and rest and (best is None or len(stem) > best[1]):
                best = (rest, len(stem))
    return (best[0], "suffix") if best else None


class Families:
    def __init__(self, heads, pool, senses, forms, vectors, apart=frozenset()):
        """heads: words; senses: their ranked meanings; forms: {inflected or variant form: headword}; apart: pairs never to join."""
        self.apart = apart
        self.heads, self.pool, self.senses, self.forms, self.vectors = heads, pool, senses, forms, vectors
        self.gloss = {w: senses.main_glosses(w) for w in heads}
        self.links = {w: senses.main_links(w) for w in heads}
        self.kind = {w: senses.all[w][0]["pos"] if senses.all[w] else None for w in heads}
        self.combining = {bare(p).lower() for es in pool.wikt.values() for e in es for m in e.get("m", []) if m[0] != "from"
                          for p in m[1:] if re.sub(r"\s*\(.*\)$", "", p).endswith("-")} | set(PREFIX)
        endings = collections.Counter(re.sub(r"\s*\(.*\)$", "", p) for es in pool.wikt.values() for e in es for m in e.get("m", []) if m[0] != "from" for p in m[1:])
        self.endings = {a for a in SUFFIX if a} | {a[1:] for a, n in endings.items() if n >= 3 and re.fullmatch(r"-[a-z]{2,}", a) and (a[1:] not in heads or len(a) < 4)}
        self.parent, self.why, self.runon_of = {}, {}, collections.defaultdict(set)
        self.itself = {w: w for w in heads}
        self.made_from = {}
        for w in heads:
            base = self.made_of(w)
            if base is None:
                continue
            if len(base) > len(w) and spelling_link(base, w):
                w, base = base, w  # "lyophobe: a lyophobic substance": it is the longer word that was made from the other
            self.made_from.setdefault(w, base)

    def lemmas(self, form):
        """The words a form may belong to, without the unlikely ones: "does" is from "do", hardly ever from "doe"."""
        found = self.pool.inflected.get(form, ())
        best = max((self.pool.zipf.get(x, 0) for x in found), default=0)
        return [x for x in found if self.pool.zipf.get(x, 0) >= best - 1.5]

    def made_of(self, w):
        """The base of a word whose definition says next to nothing else: "of or relating to tetanus", "to transform into podzol".
        Of two, the one fewer people know. Such a word cannot be asked by itself either: its definition gives it away."""
        senses = self.senses.all[w]
        if not senses:
            return None
        brief = senses[0]["gloss"][:cut_length(senses[0]["gloss"])]
        own = {t for t, _ in own_pieces(brief, w, self.itself, self.forms)}
        if not own or len({t for t in tokens(brief) if len(t) > 1 and t not in FRAME and t not in own}) > 1:
            return None
        bases = set()
        for t in own:
            itself = {b for b in (t, t.capitalize()) if b in self.heads and b != w}  # "species" is not a form of "specie" here
            bases |= itself or {b for b in (self.forms.get(t, t), self.forms.get(t.capitalize(), t), *self.lemmas(t)) if b in self.heads and b != w}
        bases = bases or {b for t in own for b in self.stems(t) if b != w}
        return min(bases, key=lambda b: (self.pool.zipf.get(b.lower(), 0), b), default=None)

    def stems(self, t):
        """The words that a regular ending was added to: "proactiveness", which no list has, leads to "proactive"."""
        return {base for affix in VERY_REGULAR if affix in SUFFIX and t.endswith(affix) and len(t) - len(affix) >= 3
                for stem in [t[: -len(affix)]] for base in (stem, stem + "e", stem[:-1] + "y" if stem.endswith("i") else stem)
                if len(base) >= 4 and base in self.heads}

    def simpler(self, base, w):
        mine, theirs = self.pool.zipf.get(w, 0), self.pool.zipf.get(base, 0)
        return len(base) < len(w) or len(base) == len(w) and theirs >= mine or len(base) <= len(w) + 3 and theirs >= mine + 0.5

    def stem_link(self, w, base):
        """A looser spelling link, only used when the definition of w names the base: "contractile", "contract"."""
        k = len(os.path.commonprefix([w, base]))
        if k < 4 or k < 0.6 * min(len(w), len(base)) or len(w) - k > 7 or len(base) - k > 4:
            return None
        if not any(w[j:] in self.endings for j in range(k - 2, k + 3)):
            return None  # what is left is a word, not an ending: "waterfall" is a compound
        front = max((len(c) for n in range(2, k + 1) if (c := w[:n]) in self.combining), default=0)
        return ("~", "suffix") if k - front >= 3 or front >= k and len(base) == k else None

    def named_bases(self, w):
        """{base: evidence} for the words in the definitions of w's main meaning that w can be built from."""
        out = {}
        for g in self.gloss[w]:
            for token in tokens(g):
                for t in {token, self.forms.get(token, token), *self.lemmas(token)}:
                    if t == w or t not in self.heads or len(t) < 3 and t not in SHORT or not self.simpler(t, w):
                        continue
                    link = spelling_link(w, t) or self.stem_link(w, t)
                    if link is None and w.endswith(token) and w[: -len(token)] in PREFIX:
                        link = (w[: -len(token)], "prefix")
                    if link:
                        out[t] = link
        return out

    def candidates(self, w):
        """{base: (affix, kind, evidence)}"""
        out = {}
        # "unpublished" is un- and a form of "publish"
        prefixed = {self.forms[w[len(a):]]: (a, "prefix") for a in PREFIX if w.startswith(a) and w[len(a):] in self.forms}

        def add(base, source, link=None):
            base = base if base in self.heads else self.forms.get(base, base)
            if base == w or base not in self.heads or len(base) < 2 or (w, base) in self.apart or source not in ("same", "only") and not self.simpler(base, w):
                return
            link = link or spelling_link(w, base) or spelling_link(w, base.lower()) or prefixed.get(base)
            if link is not None:
                out.setdefault(base, (link[0], link[1], set()))[2].add(source)

        for base, link in self.named_bases(w).items():
            add(base, "named", link)
        for e in self.pool.wikt.get(w, []):
            for kind, *parts in e.get("m", []):
                if kind == "from" or len(parts) < 2:
                    continue
                for p in parts:
                    p = re.sub(r"\s*\(.*\)$", "", p)
                    if not p.startswith("-") and not p.endswith("-"):
                        add(p if p in self.heads else p.lower(), "built")
        for b in self.runon_of.get(w, ()):
            add(b, "runon")
        for b in self.links[w]:
            add(b, "link")
        for b in self.lemmas(w):
            add(b, "inflected", spelling_link(w, b) or ("~", "suffix"))
        other = self.senses.same_as(w)
        if other and other in self.heads and other != w:
            link = spelling_link(w, other) or self.stem_link(w, other) or self.stem_link(other, w)
            if link and (self.pool.zipf.get(other, 0), -len(other), other) > (self.pool.zipf.get(w, 0), -len(w), w):
                add(other, "same", link)
        only = self.made_from.get(w)
        if only:
            add(only, "only", spelling_link(w, only) or ("~", "suffix"))
        for affix in PREFIX:
            if w.startswith(affix) and len(w) - len(affix) >= 4:
                add(w[len(affix):].lstrip("-"), "rule")
        for affix in SUFFIX:
            if affix and w.endswith(affix) and len(w) - len(affix) >= 3:
                stem = w[: -len(affix)]
                for base in (stem, stem + "e", stem + "y", stem[:-1] + "y" if stem.endswith("i") else "",
                             stem[:-1] if len(stem) > 3 and stem[-1] == stem[-2] else "", stem + "le", stem + "ate", stem + "ic", stem + "ous"):
                    if len(base) >= 3:
                        add(base, "rule")
        return out

    def alike(self, w, base, senses=6):
        """How close the main meaning of w is to the nearest meaning of base."""
        mine = [g for g in self.gloss[w] if g in self.vectors.row]
        theirs = [s["gloss"] for s in self.senses.all[base][:senses]]
        if not mine or not theirs:
            return 0.0
        return float((self.vectors.of(mine) @ self.vectors.of(theirs).T).max())

    def from_a_lesser_meaning(self, w, base, near):
        """True when w comes from a meaning of base that few people think of: "humoral" is about the humors of the body, not about fun."""
        return near >= 0.4 and self.alike(w, base, 2) < min(0.25, near - 0.2)

    def accept(self, w, base, affix, kind, sources):
        """Says why w belongs to base's family, or None."""
        level = "C" if affix == "~" else (PREFIX if kind == "prefix" else SUFFIX)[affix]
        z = self.pool.zipf
        mine, theirs = z.get(w, 0), z.get(base, 0)
        if "only" in sources:
            return "made of it"
        if "same" in sources:
            return "another name for it"
        near = self.alike(w, base)
        if kind == "suffix" and affix not in VERY_REGULAR and self.from_a_lesser_meaning(w, base, near):
            return None
        if "named" in sources:
            # a definition that uses the base is good evidence, unless the two meanings have nothing in common
            return "defined by it" if near >= {"A": -1, "B": 0.2, "C": 0.3}[level] else None
        if theirs + 1.0 < mine:
            return None  # a base much rarer than the word does not explain it
        if theirs < mine + 0.3 and "inflected" not in sources and not w.endswith("ly") and self.alike(w, base, 2) < 0.3:
            return None  # nor does one that is no better known and mostly means something else: "feckless", "feck"
        if kind == "prefix" and affix == "un" and self.kind[w] == "noun" or level == "C" and "inflected" not in sources:
            return None
        if "inflected" in sources and near >= 0.3:
            return "a form of it"
        if sources & {"runon", "link"} and near >= 0.3:
            return "linked to it"
        if level == "A" and "built" in sources and near >= 0.3:
            return "regular"
        if affix in VERY_REGULAR and mine < 2.5 and near >= (0.35 if "built" in sources else 0.45):
            return "regular"
        return None

    def build(self, runons):
        for base, w in runons:
            self.runon_of[w].add(base)
        for w in sorted(self.heads, key=lambda w: (len(w), w)):
            best = None
            for b, (affix, kind, sources) in self.candidates(w).items():
                if self.root(b) == w:
                    continue
                why = self.accept(w, b, affix, kind, sources)
                if why:
                    order = STRENGTH.index(why)
                    rank = (order, kind == "suffix", len(b), b)
                    if best is None or rank > best[0]:
                        best = (rank, b, why, affix)
            if best:
                self.parent[w] = best[1]
                self.why[w] = (best[1], best[3], best[2])
        self.cut_drift()
        return self

    def root(self, w):
        seen = 0
        while w in self.parent and seen < 20:
            w = self.parent[w]
            seen += 1
        return w

    def cut_drift(self):
        """A chain of small steps can end far from where it began. Such a word starts a family of its own."""
        def depth(w):
            n = 0
            while w in self.parent:
                w = self.parent[w]
                n += 1
            return n

        for w in sorted(self.parent, key=lambda w: (depth(w), len(w), w)):
            base, affix, why = self.why[w]
            top = self.root(w)
            if top == base or affix in VERY_REGULAR or why in ("another name for it", "made of it"):
                continue
            if self.alike(w, top) < 0.3:
                del self.parent[w]

    def heads_of_families(self, tier, max_bonus=0.7):
        """Picks each family's head: the base, unless a derived word is clearly met more often. Returns {word: head}."""
        z = {w: max(1.0, self.pool.zipf.get(w, 0)) for w in self.heads}  # below 1 the frequency list has no numbers
        groups = collections.defaultdict(list)
        for w in self.heads:
            groups[self.root(w)].append(w)
        out = {}
        for members in groups.values():
            def score(w):
                depth, x = 0, w
                while x in self.parent:
                    x = self.parent[x]
                    depth += 1
                plain = max_bonus if self.why.get(w, (0, ""))[1] not in VERY_REGULAR else 1.5
                return (round(z[w] - (max_bonus * (depth - 1) + plain if depth else 0), 3), -len(w), w)
            best = min(tier[w] for w in members)
            head = max((w for w in members if tier[w] == best), key=score)
            for w in members:
                out[w] = head
        return out
