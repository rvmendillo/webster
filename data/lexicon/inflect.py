"""The inflected forms of each word: from Wiktionary, and by the spelling rules where it gives none."""
import collections

VOWELS = "aeiou"


def add_s(w):
    if w.endswith(("s", "x", "z", "ch", "sh")):
        return w + "es"
    if w.endswith("y") and w[-2:-1] not in VOWELS:
        return w[:-1] + "ies"
    return w + "s"


def stem_for_vowel(w):
    """The spelling before -ed and -ing: "hope" gives "hop", "stop" gives "stopp". Only words with one vowel letter double."""
    if w.endswith("e") and not w.endswith(("ee", "oe", "ye")):
        return w[:-1]
    if len(w) >= 3 and w[-1] not in "wxy" + VOWELS and w[-2] in VOWELS and sum(c in VOWELS for c in w) == 1:
        return w + w[-1]
    return w


def regular(w, pos):
    """{kind: form} by rule."""
    if pos == "noun":
        return {"plural": add_s(w)}
    if pos == "verb":
        past = w + "d" if w.endswith("e") else w[:-1] + "ied" if w.endswith("y") and w[-2:-1] not in VOWELS else stem_for_vowel(w) + "ed"
        return {"present": add_s(w), "past": past, "participle": past, "ing": (w[:-2] + "y" if w.endswith("ie") else stem_for_vowel(w)) + "ing"}
    return {}


def table(pool, senses, spellings):
    """{word: {kind: [forms]}}. The first form of a kind is the usual one."""
    by_lemma = collections.defaultdict(lambda: collections.defaultdict(list))
    for form, lemmas in pool.inflected.items():
        for lemma, kinds in lemmas.items():
            for k in kinds:
                by_lemma[lemma][k].append(form)
    known = pool.enable | pool.yawl | pool.spelt
    out = {}
    for w, meanings in senses.all.items():
        forms = {k: list(v) for k, v in pool.paradigm.get(w, {}).items()}
        for k, v in by_lemma.get(w, {}).items():
            forms.setdefault(k, [])
            forms[k] += sorted((f for f in v if f not in forms[k]), key=lambda f: (-pool.zipf.get(f, 0), len(f), f))
        parts = {s["pos"] for s in meanings}
        if "past" in forms and "participle" not in forms:
            forms["participle"] = forms["past"][:1]
        for pos in ("noun", "verb"):
            if pos not in parts:
                continue
            guess = regular(w, pos)
            for kind, form in guess.items():
                if kind not in forms and form in known and " " not in form:
                    forms[kind] = [form]
        out[w] = {k: v[:3] for k, v in forms.items() if v and (k != "plural" or parts - {"verb", "adjective", "adverb"}) and (k in ("plural", "comparative", "superlative") or "verb" in parts)}
        for s in spellings[w]:
            if s != w:
                out[w].setdefault("variant", []).append(s)
        if "variant" in out[w]:
            out[w]["variant"].sort()
    return out
