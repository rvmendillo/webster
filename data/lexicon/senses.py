"""Collects each word's meanings from the dictionaries and picks its main one.

Open English WordNet gives the meanings when it has the word and part of speech; Wiktionary fills in the rest;
Webster's 1913 is used alone only for words nobody else defines.
"""
import collections
import re
import tarfile

from .headwords import POINTER, VARIANT_GLOSS
from .text import FRAME, tokens

GONE = {"obsolete", "archaic"}
OBSOLETE = GONE | {"dated", "historical"}
SELDOM = {"dated", "historical", "rare", "uncommon", "dialectal", "nonstandard", "nonce-word", "in-compounds", "poetic", "humorous", "Scotland", "India", "Philippines",
          "Singapore"}
LOOSE = {"slang", "Internet", "informal", "vulgar", "colloquial", "UK", "Australia", "New-Zealand", "Ireland"}
FUNCTION = {"pronoun", "determiner", "article", "conjunction", "preposition"}  # "thee" is archaic, and that is all it is
OLD_LABELS = {"Obs", "R", "Archaic", "Prov. Eng", "Scot"}
KEEP_TAGS = ["obsolete", "archaic", "dated", "rare", "informal", "slang", "vulgar", "offensive", "derogatory", "slur", "formal", "literary",
             "poetic", "humorous", "historical", "figuratively", "UK", "US", "Australia", "Scotland", "Ireland", "Canada", "India", "transitive",
             "intransitive", "plural-only", "euphemistic", "dialectal", "nonstandard", "colloquial", "regional"]
NOTE = re.compile(r"^\((?:usually |often |sometimes |always )?(?:followed by|used|plural|foll)\b[^)]*\)\s*", re.I)
MAX_PER_POS = 10


LINK = re.compile(r"\s*\(?https?:\S+")
QUOTE = re.compile(r"^\W*1[4-9]\d\d\b,")  # a quotation that stands in the place of a definition
END = re.compile(r"\b(?:etc|Mr|Mrs|Dr|St|Inc|Co|Jr|Sr|vs|cf|sp|spp|ca|al|No|Ltd|[A-Za-z])\.$")


# "A rock of this kind" means something only below the definition before it
BACK = re.compile(
    r"\b(?:this|these|such(?: an?)?|said) (?:\w+ )?(?:kind|sort|type|class|nature|way|manner|style|fashion|method|process|technique|plant|tree|shrub|fruit|flower|grape|bean|"
    r"animal|bird|fish|insect|breed|stone|rock|mineral|metal|cloth|fabric|material|compound|substance|dish|dance|music|game|sport|language|people|person|genus|species|"
    r"family|colou?r|boat|vessel|weapon|instrument|word|sense)s?\b(?! (?:as|that)\b)", re.I)
HAS_NAMED = re.compile(r"[;:,(]|\b(?:or|and) (?:an?|the|its|any)\b")  # what comes before can say what "this" is


def points_back(gloss):
    m = BACK.search(gloss)
    return bool(m) and not HAS_NAMED.search(gloss[:m.start()]) and len(gloss[:m.start()].split()) <= 8


def tidy(gloss):
    g = re.sub(r"\s+", " ", LINK.sub("", gloss)).strip().rstrip(";:, ")
    g = re.sub(r"\b[Nn]egroid (?=people|peoples|tribes?|inhabitants)", "", g)
    g = re.sub(r"\s+([,.;:])", r"\1", g)
    g = g.replace("--", "—").replace(" — ", " – ").replace("—", "–")
    return g


def fading(tags):
    """How far the labels of a meaning move it from everyday use: 0 not at all, 1 out of use."""
    tags = set(tags)
    return 1.0 if tags & GONE else 0.6 if tags & SELDOM else 0.3 if tags & LOOSE else 0.0


def says_something(gloss):
    return len(re.findall(r"\w", gloss)) >= 2 and not QUOTE.match(gloss) and not points_back(gloss)


def has_meaning(pool, spellings):
    """Whether a dictionary has a definition that says something by itself, for a word in any of its spellings."""
    return any(w in pool.oewn or any(not VARIANT_GLOSS.match(s["g"]) and says_something(tidy(s["g"])) for e in pool.wikt.get(w, ()) for s in e["s"])
               or any(not POINTER.match(s["text"]) and says_something(tidy(s["text"])) for e in pool.old.get(w, ()) for s in e["senses"]) for w in spellings)


def styled(gloss):
    """One look for every dictionary: a capital letter first, and no full stop after a single sentence."""
    if gloss[0].islower() and not gloss[1:2].isupper():
        gloss = gloss[0].upper() + gloss[1:]
    if gloss.endswith(".") and not gloss.endswith("..") and not END.search(gloss) and not re.search(r"[.!?] ", gloss):
        gloss = gloss[:-1]
    return gloss


SYNONYM_OF = re.compile(r"^Synonym of ([A-Za-z][\w' -]*?)(?: \(“(.+?)”\)?.*)?\.?$")
SAME_AS = re.compile(r"^(?:[Aa]n? |[Tt]he )?([A-Za-z][a-z'-]+)\.?$")
COUNT_LINE = re.compile(r"^([^%\s]+)%(\d):(\d\d):(\d\d):([^:]*):(\S*) \d+ (\d+)$")


def read_meanings(path):
    """{word: pieces of its main definition} from data/meanings.tsv."""
    with open(path, encoding="utf-8") as f:
        rows = [line.rstrip("\n").split("\t") for line in f if line.strip() and not line.startswith("#")]
    return {word: pieces.split("|") for word, pieces in rows}


def sense_counts(path):
    """How often each WordNet 3.0 sense was met in tagged text: {Open English WordNet sense id: count}."""
    out = {}
    with tarfile.open(path) as archive:
        for line in archive.extractfile("WordNet-3.0/dict/cntlist.rev").read().decode("utf-8").splitlines():
            m = COUNT_LINE.match(line.strip())
            if m:
                lemma, kind, file, number, head, head_number, count = m.groups()
                out[f"oewn-{lemma}__{kind}.{file}.{number}.{head}.{head_number}"] = int(count)
    return out


class Senses:
    def __init__(self, pool, heads, variants, counts):
        self.pool, self.counts = pool, counts
        spellings = collections.defaultdict(list)
        for w in heads:
            spellings[w].append(w)
        for v, h in variants.items():
            spellings[h].append(v)
        self.spellings = spellings
        self.lemma_of_sense = {s["id"]: e["lemma"] for es in pool.oewn.values() for e in es for s in e["senses"]}
        self.all, self.hints, self.order, self.main = {}, {}, {}, {}
        for w in heads:
            self.all[w], self.hints[w], self.order[w] = self.collect(w)

    def __getstate__(self):
        return {k: v for k, v in self.__dict__.items() if k != "pool"}  # the pool is large and has a file of its own

    def collect(self, w):
        """All meanings of a word in dictionary order, what Wiktionary puts first for each part of speech, and its order of the parts of speech."""
        pool, out = self.pool, []
        spelled = self.spellings[w]
        wikt = [e for s in spelled for e in pool.wikt.get(s, [])]
        # (part of speech, definition, how far from everyday use), in Wiktionary's order, without what is out of use unless nothing else is left
        hints = [(e["p"], tidy(s["g"]), fading(s["t"])) for e in wikt for s in [s for s in e["s"] if not VARIANT_GLOSS.match(s["g"])][:4]]
        hints = [h for h in hints if h[2] < 1] or hints
        seen_synsets = set()
        for e in (e for s in spelled for e in pool.oewn.get(s, [])):
            for s in e["senses"]:
                if s["synset"] in seen_synsets:
                    continue
                seen_synsets.add(s["synset"])
                syn = pool.synsets[s["synset"]]
                links = {self.lemma_of_sense.get(t) for k, t in s["relations"] if k in ("derivation", "pertainym", "participle")} - {None}
                ants = {self.lemma_of_sense.get(t) for k, t in s["relations"] if k == "antonym"} - {None}
                out.append({"pos": e["pos"], "gloss": tidy(syn["gloss"]), "src": "oewn", "synset": s["synset"], "field": syn["field"],
                            "tags": self.oewn_tags(s), "links": links, "ants": ants, "syns": set(), "examples": syn["examples"], "topics": [],
                            "count": self.counts.get(s["id"], 0)})
        have = {s["pos"] for s in out}
        per_pos = collections.Counter(s["pos"] for s in out)
        for e in wikt:
            if e["p"] in have and out:
                continue
            for s in e["s"]:
                if VARIANT_GLOSS.match(s["g"]) or per_pos[e["p"]] >= MAX_PER_POS or not says_something(tidy(s["g"])):
                    continue
                tags = [t for t in KEEP_TAGS if t in s["t"]]
                if have and set(tags) & {"obsolete", "nonstandard", "dialectal"}:
                    continue  # an extra part of speech is only worth showing when it is alive
                per_pos[e["p"]] += 1
                out.append({"pos": e["p"], "gloss": tidy(s["g"]), "src": "wiktionary", "synset": None, "field": None, "tags": tags,
                            "links": set(), "ants": set(s.get("n", [])), "syns": set(s.get("y", [])), "examples": s.get("e", []),
                            "topics": s.get("d", []), "count": 0, "faded": fading(s["t"])})
        if not out:
            for spelling in spelled:
                for e in pool.old.get(spelling, []):
                    for s in [x for x in e["senses"] if not POINTER.match(x["text"]) and says_something(tidy(x["text"]))][:MAX_PER_POS]:
                        tags = ["obsolete"] if "Obs" in s["labels"] else ["archaic"] if "Archaic" in s["labels"] else ["rare"] if "R" in s["labels"] else []
                        out.append({"pos": e["pos"] or "noun", "gloss": tidy(s["text"]), "src": "webster1913", "synset": None, "field": None,
                                    "tags": tags, "links": set(), "ants": set(), "syns": set(), "examples": s["quotes"],
                                    "topics": [s["field"]] if s["field"] else [], "count": 0})
        return out, hints, list(dict.fromkeys(e["p"] for e in wikt))

    def oewn_tags(self, sense):
        out = []
        for kind, target in sense["relations"]:
            if kind != "exemplifies":
                continue
            t = self.lemma_of_sense.get(target, "")
            tag = {"slang": "slang", "archaism": "archaic", "colloquialism": "informal", "obscenity": "vulgar", "ethnic slur": "slur",
                   "disparagement": "derogatory", "dirty word": "vulgar", "euphemism": "euphemistic"}.get(t)
            if tag and tag not in out:
                out.append(tag)
        return out

    def resolve_synonyms(self):
        """"Synonym of X" says nothing by itself: use the meaning of X instead, and keep X as a synonym."""
        for w, senses in self.all.items():
            for s in senses:
                m = SYNONYM_OF.match(s["gloss"]) if s["src"] == "wiktionary" else None
                if not m:
                    continue
                other = m.group(1)
                s["same_as"] = other
                s["syns"] = s["syns"] | {other}
                target = self.all.get(other) or self.all.get(other.lower())
                if m.group(2):
                    s["gloss"] = tidy(m.group(2)[0].upper() + m.group(2)[1:])
                elif target:
                    fit = [t for t in target if t["pos"] == s["pos"] and not SYNONYM_OF.match(t["gloss"])]
                    if fit:
                        s["gloss"] = fit[0]["gloss"]

    def texts(self):
        out = {s["gloss"] for senses in self.all.values() for s in senses}
        out |= {h[1] for w, hints in self.hints.items() if any(s["src"] == "oewn" for s in self.all[w]) for h in hints}
        return out

    def rank(self, vectors, chosen={}):
        """Puts each word's most used meaning first. chosen: {word: pieces of the right definition} for words that were checked by hand.

        WordNet counts how often a meaning was met in tagged text, but most words were never tagged. For those, the
        meaning that matches Wiktionary's first living definition comes first.
        """
        for w, senses in self.all.items():
            if not senses:
                self.main[w] = None
                continue
            order, hints, known = self.order[w], self.hints[w], any(s["src"] == "oewn" for s in senses)
            total = collections.Counter()
            for s in senses:
                total[s["pos"]] += s["count"]
            tagged = sum(total.values())
            near = None
            if len(senses) > 1 and hints and known:
                near = vectors.of([s["gloss"] for s in senses]) @ vectors.of([h[1] for h in hints]).T
            circular = [self.circular(w, s["gloss"]) for s in senses]
            scores = []
            for i, s in enumerate(senses):
                x = -0.03 * i
                if tagged:
                    x += 1.3 * s["count"] / (tagged + 4)  # a handful of taggings says little
                if tagged >= 5:
                    pass
                elif s["pos"] in order:
                    x -= 0.25 * order.index(s["pos"])
                else:
                    x -= 0.5
                if near is not None:
                    # a definition of Wiktionary is of course like itself
                    most = 1.0 if s["src"] == "oewn" else 0.5
                    x += max((min(most, float(near[i, j])) - 0.1 * j - 0.7 * hints[j][2] if hints[j][0] == s["pos"] else 0.0) for j in range(near.shape[1])) * (0.5 if tagged >= 5 else 1.0)
                if known and s["src"] != "oewn":
                    x -= 0.35  # WordNet leaves out what is seldom used
                if circular[i]:
                    x -= 0.6
                x -= s.get("faded", fading(s["tags"])) * (0.2 if s["pos"] in FUNCTION else 1.0)
                scores.append(x)
            best = max(range(len(senses)), key=lambda i: scores[i])
            if near is not None and tagged < 5 and not hints[0][2] and hints[0][0] == senses[best]["pos"]:
                # the meaning that says the same as the first one of Wiktionary
                fit = [i for i, s in enumerate(senses) if s["pos"] == hints[0][0] and not set(s["tags"]) & OBSOLETE and not circular[i] and near[i, 0] >= 0.45]
                first = max(fit, key=lambda i: near[i, 0], default=best)
                if senses[best]["count"] <= senses[first]["count"] + 1:
                    best = first
            for piece in chosen.get(w, ()):
                found = [i for i, s in enumerate(senses) if piece.lower() in s["gloss"].lower()]
                if found:
                    best = found[0]
                    break
            scores[best] = max(scores) + 1
            kinds = sorted({s["pos"] for s in senses}, key=lambda p: -max(scores[i] for i, s in enumerate(senses) if s["pos"] == p))
            self.all[w] = [senses[i] for i in sorted(range(len(senses)), key=lambda i: (kinds.index(senses[i]["pos"]), i != best, -scores[i] if senses[i]["src"] == "oewn" and not tagged else i))]
            self.main[w] = 0

    def circular(self, w, gloss):
        """True for a meaning that only leads to another meaning of the same word: "to play a fanfare", "the quantity contained in a jug"."""
        words = {t for t in tokens(gloss) if len(t) > 1}
        own = {t for t in words if t == w.lower() or w in self.pool.inflected.get(t, ()) and t not in self.all}
        return bool(own) and len(words - own - FRAME) < 2

    def group(self, vectors, same=0.38):
        """Numbers the meanings of a word so that near-identical ones share a number. A test never sets those against each other."""
        for senses in self.all.values():
            if not senses:
                continue
            v = vectors.of([s["gloss"] for s in senses])
            leaders = []
            for i, s in enumerate(senses):
                alike = [float(v[i] @ v[j]) for j in leaders]
                if alike and max(alike) >= same:
                    s["cluster"] = alike.index(max(alike))
                else:
                    s["cluster"] = len(leaders)
                    leaders.append(i)

    def main_glosses(self, w):
        """Definitions of the main meaning, one from each dictionary that has the word."""
        senses = self.all[w]
        if not senses:
            return []
        out = [senses[0]["gloss"]]
        if self.hints[w] and self.hints[w][0][1] not in out and (senses[0]["src"] != "oewn" or self.pool.zipf.get(w, 0) < 3.5):
            out.append(self.hints[w][0][1])
        return out

    def main_links(self, w):
        return self.all[w][0]["links"] if self.all[w] else set()

    def same_as(self, w):
        """The word this one is only another name for ("Synonym of dendrological", "a promontory"), if any."""
        senses = self.all[w]
        if not senses:
            return None
        if senses[0].get("same_as"):
            return senses[0]["same_as"]
        m = SAME_AS.match(senses[0]["gloss"])
        return m.group(1) if m else None
