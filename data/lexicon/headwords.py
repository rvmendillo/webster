"""Chooses the words: which spellings are words of their own, which are forms or variants, and which set each is in.

Sets: 0 Core (Open English WordNet, ENABLE, 12Dicts), 1 More (words of other dictionaries that are not in Core: YAWL,
and Wiktionary words that people use today), 2 Old (only in Webster's 1913).
"""
import collections
import re

from .text import STOP

CORE, MORE, OLD = 0, 1, 2
SOURCES = ["oewn", "enable", "12dicts", "yawl", "wiktionary", "webster1913"]
BIT = {s: 1 << i for i, s in enumerate(SOURCES)}

LOWER = re.compile(r"^[a-z]+(?:[-'][a-z]+)*$")
TITLE = re.compile(r"^[A-Z][a-z]+(?:-[A-Za-z]+)*$")
ROMAN = re.compile(r"^m{0,3}(?:cm|cd|d?c{0,3})(?:xc|xl|l?x{0,3})(?:ix|iv|v?i{0,3})$")
VARIANT_GLOSS = re.compile(
    r"^(?:[A-Z][\w,/' ()-]*\s)?(?:spelling|form|version|variant|letter-case form|typography|rendering|pronunciation spelling|"
    r"(?:regional|dated|obsolete|archaic|rare|nonstandard|dialectal|informal|less common|alternative)\s+\w+)\s+of\s+([A-Za-z'-]+)"
    r"(?:\s\([^)]*\))?[.,;:]?$")
# what Webster's 1913 says of a spelling that is only a form of another word: "Imp. & p. p. of Lend.", ", pl. of Phalanx.", "Of Know"
LEAD = r"^\W*(?:(?i:\([^)]*\)|obs|the|an?|both|sing|indic|pres|archaic|old|contr|contracted|irregular|strong|same|form|pers|3d|2d|1st|3rd|2nd|first|third|second)\b\W*)*"
FORM_OF = (r"(?:(?i:imp|imperative|p|pr|pl|plur|plural|pret|preterit|compar|superl|comparative|superlative|past|participle|present|gen|genitive|pers|pat tense)\b.{0,40}\bof\b\W{0,2}(?:[A-Z]|th[ia][st]\b)"
           r"|[Oo]f [A-Z][a-z'-]+\.?$)")
# and what it says when the meaning stands elsewhere: "See Rostrum, 2.", "Same as Slav."
OLD_FORM = re.compile(LEAD + FORM_OF)
POINTER = re.compile(LEAD + f"(?:{FORM_OF}|[Ss]ee [A-Z]|(?:[Tt]he )?[Ss]ame as [A-Z]|(?i:variant|form|spelling) of )")
INFLECTION_TAGS = {"plural", "past", "participle", "present", "gerund", "comparative", "superlative", "third-person", "singular"}
UNUSUAL = {"obsolete", "archaic", "nonstandard", "error-unknown-tag", "dialectal", "dated", "rare", "proscribed"}
NOT_VARIANT = {"abbreviation", "initialism", "acronym", "ellipsis", "clipping", "contraction", "symbol"}
DIALECT = {"Scotland", "Northern-England", "Geordie", "Yorkshire", "Singlish", "Manglish", "Multicultural-London-English", "Hawaii"}
BAD_TAGS = {"obsolete", "misspelling", "nonstandard", "dialectal", "pronunciation-spelling", "eye-dialect", "misconstruction", "nonce-word"}


class Pool:
    """Everything the dictionaries say about each spelling."""

    def __init__(self, oewn_entries, synsets, enable, twelve, yawl, zipf, wikt_entries, w1913):
        self.enable, self.twelve, self.yawl, self.zipf = enable, twelve, yawl, zipf
        self.synsets = synsets
        self.oewn = collections.defaultdict(list)
        for e in oewn_entries:
            self.oewn[e["lemma"]].append(e)
        self.old = collections.defaultdict(list)
        for e in w1913:
            for h in e["heads"]:
                if LOWER.match(h):
                    self.old[h].append(e)
        self.wikt = collections.defaultdict(list)
        self.names = set()
        self.spelt = set()  # every spelling Wiktionary knows, to tell old words from printing errors
        self.inflected = collections.defaultdict(dict)  # form -> {lemma: {kinds}}
        self.paradigm = collections.defaultdict(lambda: collections.defaultdict(list))  # word -> {kind: [forms, usual one first]}
        self.variant_of = collections.defaultdict(collections.Counter)  # spelling -> {headword: votes}
        self.misspelt = {}
        self.separate = twelve["2of12"] | twelve["6of12"]  # lists that leave out inflections unless defined on their own
        self.listed = set().union(*(twelve[k] for k in ("2of12", "6of12", "3esl", "3of6all", "5d+2a", "neol2016")))
        for e in wikt_entries:
            self._add(e)

    def _add(self, e):
        w, pos = e["w"], e["p"]
        self.spelt.add(w)
        if pos == "name":
            self.names.add(w)
            if w.islower():
                return
        for kind, target, tags in e.get("l", []):
            tags = set(tags)
            if not (LOWER.match(target) or TITLE.match(target)):
                continue
            if "misspelling" in tags:
                self.misspelt[w] = target
            elif kind == "form_of" and tags & INFLECTION_TAGS:
                self.inflected[w].setdefault(target, set()).update(form_kinds(tags))
            elif kind == "alt_of" and not tags & NOT_VARIANT:
                self.variant_of[w][target] += 1
        real = []
        for s in e.get("s", []):
            m = VARIANT_GLOSS.match(s["g"])
            if m and (LOWER.match(m.group(1)) or TITLE.match(m.group(1))):
                self.variant_of[w][m.group(1)] += 1
            elif "misspelling" in s["t"]:
                self.misspelt.setdefault(w, "")
            else:
                real.append(s)
        for form, tags in e.get("f", []):
            tags = set(tags)
            if form != w and LOWER.match(form.lower()) and tags & INFLECTION_TAGS and not tags & UNUSUAL:
                self.inflected[form].setdefault(w, set()).update(form_kinds(tags))
                for kind in form_kinds(tags):
                    if form not in self.paradigm[w][kind]:
                        self.paradigm[w][kind].append(form)
        if real and pos != "name":
            e = dict(e, s=real)
            self.wikt[w].append(e)

    def oewn_field(self, w, field):
        return any(self.synsets[s["synset"]]["field"] == field for e in self.oewn.get(w, []) for s in e["senses"])

    def defined(self, w):
        return w in self.wikt or w in self.oewn or w in self.old

    def separately_defined(self, w):
        """True when some dictionary treats an inflected spelling as a word of its own."""
        if w in self.separate:
            return True
        if w in self.old and any(e["senses"] and e["pos"] for e in self.old[w]):
            return w in self.oewn or w in self.wikt
        return w in self.oewn and w in self.wikt and any(e["p"] in ("noun", "adjective", "adverb") for e in self.wikt[w])


KINDS = ["variant", "plural", "past", "participle", "ing", "present", "comparative", "superlative"]


def form_kinds(tags):
    """The kinds of inflected form that Wiktionary's tags name."""
    if "participle" in tags and "past" in tags:
        return {"participle"}
    if "past" in tags:
        return {"past"}
    if "gerund" in tags or "participle" in tags and "present" in tags:
        return {"ing"}
    if "comparative" in tags:
        return {"comparative"}
    if "superlative" in tags:
        return {"superlative"}
    if "third-person" in tags:
        return {"present"} if "plural" not in tags else set()
    if "plural" in tags and not tags & {"present", "indicative", "subjunctive", "imperative", "first-person", "second-person"}:
        return {"plural"}
    return set()


REGULAR = ("s", "ed", "ing", "er", "est")
GRAMMAR = STOP | {"ought", "ye", "hers", "theirs", "us", "yourself", "themselves", "ourselves", "yourselves", "whom"}
FADED = {"obsolete", "archaic", "dated", "rare", "dialectal", "nonstandard", "Scotland", "Northern-England"}


def base_of(pool, w):
    """The commonest word that w may be an inflected form of, unless w is much more common than it: "pants" is hardly ever from "pant"."""
    z = lambda x: pool.zipf.get(x.lower(), 0)
    return max((b for b in pool.inflected.get(w, ()) if b.lower() != w.lower() and z(b) >= z(w) - 1.0), key=lambda b: (z(b), b), default=None)


def only_a_form(pool, w):
    """True for a word that the lists hold because it is a form of another: "buttons", also the dung of sheep, or "ate", also an elder sister.

    The short lists leave out regular forms unless they are words of their own, but they do hold the irregular ones."""
    if w in pool.oewn or w in GRAMMAR or w in pool.separate and w.endswith(REGULAR):
        return False
    return base_of(pool, w) is not None


def in_use(pool, w):
    """True when Wiktionary has a meaning of w that is not old, rare or local."""
    return any(not set(s["t"]) & FADED for e in pool.wikt.get(w, ()) for s in e["s"])


def only_a_name(pool, w):
    """True for "chinese" and "november": only Webster's 1913 has them, and it prints every word with a capital. "kaiser" is in lists of common words."""
    if not w.islower() or w in pool.enable or w in pool.listed or w in pool.wikt or w in pool.oewn or w not in pool.old:
        return False
    title = "-".join(x.capitalize() for x in w.split("-"))
    return title in pool.wikt or title in pool.oewn or title in pool.names


def only_abbreviation(pool, w):
    if w in pool.enable or w in pool.separate:
        return False
    if not re.search(r"[aeiouy]", w):
        return True
    es = pool.wikt.get(w, [])
    return bool(es) and all({"abbreviation", "initialism", "acronym"} & set(s["t"]) for e in es for s in e["s"])


def candidates(pool, more_zipf=1.5):
    """Returns ({spelling: set}, {spelling: why it was left out})."""
    chosen, dropped = {}, {}

    def consider(w, tier):
        if w in chosen or w in dropped:
            return
        why = reason_to_drop(pool, w, tier)
        if why:
            dropped[w] = why
        else:
            chosen[w] = tier

    for w in pool.oewn:
        if LOWER.match(w):
            consider(w, CORE)
    for w in sorted(pool.enable) + sorted(x for x in pool.listed if LOWER.match(x)):
        consider(w, CORE if not only_a_form(pool, w) else MORE if in_use(pool, w) else OLD)
    for w in sorted(pool.listed | set(pool.oewn)):
        if TITLE.match(w) and w.lower() not in chosen and is_capital_word(pool, w):
            consider(w, CORE)
    for w in sorted(pool.yawl):
        consider(w, MORE)
    for w, entries in pool.wikt.items():
        if LOWER.match(w) and w not in chosen and w not in dropped and is_used(pool, w, entries, more_zipf):
            consider(w, MORE)
    for w in list(pool.old):
        if w not in chosen and w not in dropped:
            title = "-".join(x.capitalize() for x in w.split("-"))
            if w not in pool.spelt and title in pool.spelt:
                if title not in chosen and is_capital_word(pool, title):
                    pool.old[title] = pool.old[w]
                    consider(title, OLD)
            elif title in chosen:
                dropped[w] = "written with a capital"  # the entry of 1913 is about "June", not about "june", to rush
            else:
                consider(w, OLD)
    return chosen, dropped


def reason_to_drop(pool, w, tier):
    if not pool.defined(w):
        return "no meaning"
    if len(w) == 1 and w not in ("a", "o", "I"):
        return "letter"
    if ROMAN.match(w) and w not in pool.enable:
        return "number"
    if only_abbreviation(pool, w):
        return "abbreviation"
    if only_a_name(pool, w):
        return "written with a capital"
    if w in pool.misspelt and w not in pool.listed and w not in pool.oewn and w not in pool.wikt:
        return "misspelling"
    if w in pool.inflected and not pool.separately_defined(w) or only_a_form(pool, w) and not in_use(pool, w) and w not in pool.old:
        return "inflected form"
    if "-" in w and w not in pool.listed and w not in pool.enable and w not in pool.wikt and w not in pool.old:
        return "phrase with a hyphen"
    if tier == OLD and w not in pool.spelt and w not in pool.yawl:
        return "printing error or unknown today"
    if w in pool.old and w not in pool.wikt and w not in pool.oewn:
        senses = [s["text"] for e in pool.old[w] for s in e["senses"]]
        if not senses:
            return "no meaning"
        if all(OLD_FORM.match(t) for t in senses):
            return "inflected form"
    return None


PEOPLE = re.compile(r"\b(?:member|native|inhabitant|person|people|follower|adherent|believer|speaker|supporter|citizen|resident)\b", re.I)
NAME_GLOSS = re.compile(
    r"\b(?:given name|surname|nickname|named|placename|city|town|village|river|county|state|province|genus|constellation|brand|trademark)\b", re.I)
RELATING = re.compile(
    r"^(?:\([^)]*\)\s*)?(?:Of|Pertaining|Relating|Related|Having|From|In|Characteri[sz]|Typical|Resembl|Belonging|Follow|Being|Similar|"
    r"Adher|Suggest|Reminiscent|According|Descri|Denot|Native|Influenced|Associated|Like|Containing|Using|Speaking|Situated)", re.I)


TRIBE = re.compile(r"\b(?:peoples?|tribe|ethnic|nation|indigenous|native|inhabitant|descended)\b")
OF_A_PLACE = re.compile(r"(?:[ae]n|ic|ish|ese|ene|ite|oic|ous|ch)$")


def is_capital_word(pool, w):
    """Peoples, faiths, eras, days and words made from names, but not the names of people and places themselves.

    Wiktionary finds a meaning for nearly every name: "Barbados" is also "to press-gang", "Peoria" a tribe. So a word that is a
    name too, and that WordNet does not have, must look like one that is made from a name, or be rare enough not to be a city."""
    entries, known = pool.wikt.get(w, []), w in pool.oewn
    name = w in pool.names and not known
    rare = pool.zipf.get(w.lower(), 0) < 2.7
    everyday = any(w in pool.twelve[x] for x in ("6of12", "3esl"))
    for e in entries:
        glosses = [s["g"] for s in e["s"][:2]]
        if e["p"] == "adjective" and any(RELATING.match(g) and not NAME_GLOSS.search(g[:60]) for g in glosses) and (not name or everyday or OF_A_PLACE.search(w)):
            return True
        if e["p"] in ("verb", "adverb") and w in pool.listed and (known or w.endswith("ize")):
            return True
        if e["p"] == "noun" and any(PEOPLE.search(g) and not NAME_GLOSS.search(g) and (not name or rare and TRIBE.search(g)) for g in glosses):
            return True
    return pool.oewn_field(w, "noun.time")


def is_used(pool, w, entries, more_zipf):
    """A Wiktionary word that people use today, not a name, a brand, a command, a coinage or a dialect form."""
    z = pool.zipf.get(w, 0)
    if z < more_zipf or len(w) < 5 and z < 3 or "'" in w or w.capitalize() in pool.names or w.capitalize() in pool.wikt or w.upper() in pool.spelt:
        return False
    return any(not set(s["t"]) & (BAD_TAGS | DIALECT | {"vulgar", "offensive", "slur"}) for e in entries for s in e["s"])


def fold_variants(pool, chosen):
    """Maps each variant spelling to one headword. Returns {variant: headword}."""
    def weight(w):
        return (w in pool.separate, w in pool.enable, w in pool.listed, w in pool.oewn, pool.zipf.get(w, 0), -len(w), w)

    parent = {}

    def find(w):
        while parent.get(w, w) != w:
            w = parent[w]
        return w

    for w in sorted(chosen):
        if w in pool.wikt:
            continue  # has meanings of its own
        targets = [t for t, _ in pool.variant_of.get(w, collections.Counter()).most_common() if t in chosen and t != w]
        if not targets and w in pool.old:
            targets = old_references(pool, w, chosen)
        if not targets and "-" in w and w.replace("-", "") in chosen:
            targets = [w.replace("-", "")]
        if not targets:
            continue
        a, b = find(w), find(targets[0])
        if a != b:
            keep, drop = (a, b) if weight(a) > weight(b) else (b, a)
            parent[drop] = keep
    return {w: find(w) for w in chosen if find(w) != w}


def old_references(pool, w, chosen):
    """1913 entries that only say 'See Embargo.' or 'Same as Embargo.'"""
    texts = [s["text"] for e in pool.old[w] for s in e["senses"]]
    if not texts:
        return []
    out = []
    for t in texts:
        m = re.match(r"^(?:See|Same as|A variant of|An? (?:old|obsolete) (?:form|spelling) of)\s+([A-Z][a-z'-]+)(?:, (?:n|v|a|adv)\.)?\.?$", t)
        if not m or m.group(1).lower() not in chosen or m.group(1).lower() == w:
            return []
        out.append(m.group(1).lower())
    return out[:1]


def source_bits(pool, spellings):
    bits = 0
    for w in spellings:
        if w in pool.oewn:
            bits |= BIT["oewn"]
        if w in pool.enable:
            bits |= BIT["enable"]
        if w in pool.listed:
            bits |= BIT["12dicts"]
        if w in pool.yawl:
            bits |= BIT["yawl"]
        if w in pool.wikt:
            bits |= BIT["wiktionary"]
        if w in pool.old:
            bits |= BIT["webster1913"]
    return bits
