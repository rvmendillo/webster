"""English Wiktionary, from the machine-readable extract at kaikki.org.

One pass over the extract keeps single words and only the fields the database needs. The result is cached as JSON
lines, one entry (a word with one part of speech and one origin) per line:

  w word · p part of speech · s senses [{g gloss, t tags, d topics, e examples [[text, kind, year, start, end]], y synonyms, n antonyms}]
  l links to another entry [[kind, target, tags]] (inflected forms, spelling variants, misspellings)
  f inflected forms and variants [[form, tags]] · i IPA · o origin · m word building [[kind, part, part, ...]]
  y synonyms · n antonyms · c topic categories
"""
import gzip
import json
import multiprocessing as mp
import re
import subprocess

import orjson

WORD = re.compile(r"^[A-Za-z]+(?:[-'][A-Za-z]+)*$")
POS = {
    "noun": "noun", "adj": "adjective", "verb": "verb", "adv": "adverb", "intj": "interjection", "pron": "pronoun",
    "prep": "preposition", "num": "number", "det": "determiner", "conj": "conjunction", "particle": "particle",
    "article": "article", "contraction": "contraction", "name": "name",
}
BUILD = {
    "suffix": "suffix", "suf": "suffix", "prefix": "prefix", "pre": "prefix", "affix": "affix", "af": "affix", "surf": "affix",
    "confix": "confix", "con": "confix", "compound": "compound", "com": "compound", "com+": "compound", "blend": "blend",
    "univerbation": "compound", "clipping": "clipping", "back-formation": "back", "bf": "back",
}
ORIGIN = {"der", "der+", "bor", "bor+", "lbor", "ubor", "inh", "inh+", "uder", "derived", "borrowed", "inherited", "learned borrowing", "root"}
AFFIX_CATEGORY = re.compile(r"^English (?:terms|nouns|adjectives|verbs|adverbs) (prefixed|suffixed) with ([^ ]+)")
NOT_TOPIC = re.compile(
    r"^(?:English|Terms|Pages|Entries|Requests|Quotation|Middle|Old|Places|Villages|Towns|Cities|.*(?:translations|transliterations|"
    r"with .*links?|header|English)$)")
YEAR = re.compile(r"\b(1[3-9]\d\d|20[0-2]\d)\b")
SURFACE = re.compile(r"(?:From|from|analysis,|Equivalent to|equivalent to|analy[sz]able as)\s+((?:[\w'-]+(?:\s\([^)]*\))?\s\+\s)+[\w'-]+)")
CLEAN = re.compile(r"\s+")


def origin_text(text, word):
    """The sentence or two that say where a word comes from, without the etymology tree some pages start with."""
    if not text:
        return None
    if text.startswith("Etymology tree"):
        lines = text.split("\n")
        last = max((i for i, x in enumerate(lines) if x == f"English {word}"), default=None)
        if last is None:
            return None
        text = " ".join(lines[last + 1:])
    text = CLEAN.sub(" ", text).strip()
    if len(text) > 320:
        cut = text.rfind(". ", 80, 320)
        text = text[: cut + 1] if cut > 0 else text[:317].rsplit(" ", 1)[0].rstrip(",;") + "…"
    return text or None


def slim(line):
    e = orjson.loads(line)
    word = e.get("word", "").replace("’", "'")
    pos = POS.get(e.get("pos"))
    if pos is None or not WORD.match(word):
        return None
    senses, links, build = [], [], []
    topics = set()
    for s in e.get("senses", []):
        tags = s.get("tags", [])
        for c in s.get("categories", []):
            c = c["name"] if isinstance(c, dict) else c
            m = AFFIX_CATEGORY.match(c)
            if m:
                build.append([m.group(1)[:-2], m.group(2)])
            elif not NOT_TOPIC.match(c):
                topics.add(c)
        for kind in ("form_of", "alt_of"):
            for x in s.get(kind, []):
                if x.get("word"):
                    links.append([kind, x["word"].replace("’", "'"), tags])
        glosses = s.get("glosses")
        if not glosses or "form-of" in tags or "alt-of" in tags or "no-gloss" in tags:
            continue
        x = {"g": CLEAN.sub(" ", glosses[-1]).strip(), "t": tags}
        if len(glosses) > 1:
            x["h"] = CLEAN.sub(" ", glosses[0]).strip()
        if s.get("topics"):
            x["d"] = s["topics"]
        found = []
        for q in s.get("examples", []):
            text = q.get("text")
            spans = q.get("bold_text_offsets")
            if not text or not spans or len(text) > 420:
                continue
            m = YEAR.search(q.get("ref", ""))
            found.append([text, q.get("type", ""), int(m.group(1)) if m else 0, spans[0][0], spans[0][1], q.get("ref", "")[:160]])
        if found:
            x["e"] = found
        for key, short in (("synonyms", "y"), ("antonyms", "n")):
            if s.get(key):
                x[short] = [z["word"] for z in s[key] if z.get("word")][:20]
        senses.append(x)
    out = {"w": word, "p": pos}
    if senses:
        out["s"] = senses
    if links:
        out["l"] = links
    forms = [[f["form"], f.get("tags", [])] for f in e.get("forms", []) if f.get("form") and WORD.match(f["form"].replace("’", "'"))]
    if forms:
        out["f"] = forms[:60]
    if not senses:
        return out
    ipa = [(s["ipa"], s.get("tags", [])) for s in e.get("sounds", []) if s.get("ipa", "").startswith("/")]
    if ipa:
        ranked = sorted(ipa, key=lambda x: (0 if any(t in x[1] for t in ("General-American", "US", "GenAm")) else 1 if not x[1] else 2))
        out["i"] = ranked[0][0]
    text = e.get("etymology_text")
    origin = origin_text(text, word)
    if origin:
        out["o"] = origin
    for t in e.get("etymology_templates", []):
        name, args = t.get("name"), t.get("args", {})
        if name in BUILD:
            parts = [args[k] for k in sorted((k for k in args if k.isdigit() and k != "1"), key=int) if args[k]]
            if parts:
                build.append([BUILD[name]] + parts[:5])
        elif name in ORIGIN and args.get("3") and args.get("2") in ("la", "LL.", "ML.", "NL.", "VL.", "la-lat", "la-med", "la-new", "la-vul", "la-cla", "grc", "fr", "fro", "frm", "ang", "enm", "it", "es", "de", "nl", "non", "gem-pro", "gmw-pro", "ar", "xno"):
            build.append(["from", args["2"], args["3"]])
    m = SURFACE.search(origin or "")
    if m:
        build.append(["affix"] + [re.sub(r"\s\([^)]*\)", "", p).strip() for p in m.group(1).split(" + ")][:5])
    if build:
        out["m"] = build
    for key, short in (("synonyms", "y"), ("antonyms", "n")):
        if e.get(key):
            out[short] = [z["word"] for z in e[key] if z.get("word")][:40]
    for c in e.get("categories", []):
        c = c["name"] if isinstance(c, dict) else c
        m = AFFIX_CATEGORY.match(c)
        if m:
            build.append([m.group(1)[:-2], m.group(2)])
        elif not NOT_TOPIC.match(c):
            topics.add(c)
    if build:
        out["m"] = build
    if topics:
        out["c"] = sorted(topics)[:20]
    return out


def _work(lines):
    out = [orjson.dumps(o) for o in map(slim, lines) if o]
    return b"\n".join(out) + (b"\n" if out else b"")


def _chunks(path, size=16_000_000):
    proc = subprocess.Popen(["zcat", str(path)], stdout=subprocess.PIPE, bufsize=1 << 24)
    buf, n = [], 0
    for line in proc.stdout:
        buf.append(line)
        n += len(line)
        if n > size:
            yield buf
            buf, n = [], 0
    if buf:
        yield buf
    if proc.wait():
        raise RuntimeError(f"zcat failed on {path}")


def extract(source, target, workers=3):
    """Writes the slimmed entries to target (gzip JSON lines)."""
    with mp.Pool(workers) as pool, gzip.open(target, "wb", compresslevel=1) as f:
        for block in pool.imap(_work, _chunks(source)):
            f.write(block)


def read(target):
    with gzip.open(target, "rb") as f:
        for line in f:
            yield json.loads(line) if orjson is None else orjson.loads(line)
