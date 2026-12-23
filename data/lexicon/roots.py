"""Links words to the word parts of data/roots.tsv."""
import re


def read(path):
    """[(part, kind, language, meaning, [words])]"""
    out = []
    with open(path, encoding="utf-8") as f:
        for line in f:
            if not line.startswith("#"):
                part, kind, language, meaning, words = line.rstrip("\n").split("|")
                out.append((part, kind, language, meaning, words.split()))
    return out


def spellings(part):
    """The letters to look for in a word: "ad-, ac-" gives ["ad", "ac"]."""
    return [p.strip(" -") for p in re.sub(r"\([^)]*\)", "", part).split(",") if p.strip(" -")]


def link(rows, heads, variants, head_of):
    """{word: [index of part]}. A part spreads from the words listed with it to their families, where the spelling allows it."""
    family = {}
    for w, h in head_of.items():
        family.setdefault(h, []).append(w)
    out = {}
    for i, (part, kind, _, _, words) in enumerate(rows):
        forms = spellings(part)
        for w in words:
            w = w if w in heads else variants.get(w)
            if w is None:
                continue
            for x in family[head_of[w]]:
                low = x.lower()
                if x == w or (kind == "prefix" and any(low.startswith(f) for f in forms) and w[:4] == low[:4]) or (
                        kind == "root" and any(f in low for f in forms) and w[:4] == low[:4]):
                    if i not in out.setdefault(x, []):
                        out[x].append(i)
    return out
