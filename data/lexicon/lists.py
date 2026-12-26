"""Word lists and frequencies: ENABLE, 12Dicts and wordfreq."""
import gzip
import re
import zipfile

import msgpack

ANNOTATION = re.compile(r"[^A-Za-z' -]+$")


def enable(path):
    """ENABLE: a public-domain list of 172,820 lower-case words and their inflections."""
    with open(path, encoding="ascii") as f:
        return {w.strip() for w in f if w.strip()}


def twelve_dicts(path):
    """12Dicts 6.0.2: {list name: words}, without annotation marks, phrases or abbreviations.

    Each list says in how many of its source dictionaries a word had to appear, so together they show how widely a
    word is recorded.
    """
    wanted = {
        "6of12": "American/6of12.txt", "2of12": "American/2of12.txt", "2of12inf": "American/2of12inf.txt",
        "3esl": "American/3esl.txt", "3of6all": "International/3of6all.txt", "3of6game": "International/3of6game.txt",
        "5d+2a": "International/5d+2a.txt", "neol2016": "Special/neol2016.txt", "2of5core": "Special/2of5core.txt",
    }
    out = {}
    with zipfile.ZipFile(path) as z:
        for name, member in wanted.items():
            words = set()
            for line in z.read(member).decode("latin-1").splitlines():
                raw = line.strip()
                if not raw or raw.startswith("-") or raw.endswith((".", "-")) or ":" in raw or "^" in raw and name == "6of12":
                    continue
                w = ANNOTATION.sub("", raw)
                if w and " " not in w and "." not in w:
                    words.add(w)
            out[name] = words
    return out


def wordfreq(path):
    """wordfreq 3.1.1: {word: Zipf frequency}. 3 means once per million words, 6 once per thousand."""
    with zipfile.ZipFile(path) as z:
        data = msgpack.unpackb(gzip.decompress(z.read("wordfreq/data/large_en.msgpack.gz")), raw=False)
    out = {}
    for centibels, words in enumerate(data[1:]):
        for w in words:
            out[w] = round(9 - centibels / 100, 2)
    return out
