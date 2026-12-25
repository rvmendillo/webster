"""Webster's Revised Unabridged Dictionary (G. & C. Merriam, 1913), from Project Gutenberg's plain text.

The text marks a headword by a line in capitals ("OBDURATE", "OBDURE; OBDURED"), followed by a line with the
pronunciation and part of speech, the etymology in square brackets, then numbered senses or "Defn:" paragraphs,
with quotations on lines of their own that end in the author's name.
"""
import re

HEAD = re.compile(r"^[A-Z][A-Z0-9 ;'\-.&]*$")
POS_MAP = [
    (re.compile(r"\bv\.\s?(?:t|i)\b|\bv\.\s?(?:t|i)\.|\bv\.(?=\s|$)|\bimp\b|\bp\. ?p\b"), "verb"),
    (re.compile(r"\badv\b"), "adverb"),
    (re.compile(r"\ba\.|\badj\b|\bp\. ?a\b"), "adjective"),
    (re.compile(r"\bn\.|\bn\b(?=;|,| ?pl)"), "noun"),
    (re.compile(r"\bprep\b"), "preposition"),
    (re.compile(r"\bconj\b"), "conjunction"),
    (re.compile(r"\binterj\b"), "interjection"),
    (re.compile(r"\bpron\b"), "pronoun"),
]
LABEL = re.compile(r"\[(Obs|R|Archaic|Colloq|Prov\. Eng|Scot|Poetic|Low|Slang|Cant|Local)[^\]]*\]")
NUMBERED = re.compile(r"^(\d{1,2})\.\s+(.*)$")
LETTERED = re.compile(r"^\(([a-z])\)\s+(.*)$")
FIELD = re.compile(r"^\(([A-Z][A-Za-z .&,]+)\)\s*")
RUNON = re.compile(r"--\s+([A-Z][A-Za-z\"*`'\- ]+?),\s+(n|a|adv|v\. ?[ti])\.")
TITLE = r"(?:[A-Z]\.|Dr\.|Sir|Bp\.|Abp\.|Lord|Bishop|Archbishop|Mrs\.|Mr\.|Miss|Rev\.|St\.|Ld\.|Prof\.|Lady|Judge|Jer\.|Jno\.|Geo\.|Wm\.|Chas\.|Jas\.|Thos\.|Robt\.|Lieut\.|Capt\.|Col\.|Gen\.|Sam\.|Edw\.|Beau\.)"
AUTHOR = re.compile(
    r"^(.*?[.!?;,][\"']?)\s+("
    r"(?:" + TITLE + r"\s?)*[A-Z][A-Za-z'\-]+\.?(?:\s(?:&|and|of|de)\s[A-Z][A-Za-z.]+|\s[A-Z][A-Za-z.]*){0,2}(?:\s\([^)]*\))?"
    r"(?:\s[ivxlc]+\.\s?\d+(?:,\s?\d+)*)?\.?)$"
)


def plain(word):
    """'Ob"du*rate*ly' -> 'obdurately'."""
    return re.sub(r"[^A-Za-z\- ]", "", word.replace("*", "").replace('"', "").replace("`", "")).strip().lower()


def blocks(path):
    """Yields (headwords, lines) for each entry."""
    with open(path, encoding="utf-8") as f:
        text = f.read()
    start = text.index("*** START OF")
    end = text.index("*** END OF")
    lines = text[start:end].splitlines()[1:]
    heads, body, blank = None, [], True
    for line in lines:
        line = line.rstrip()
        if blank and HEAD.match(line) and len(line) < 60 and not re.fullmatch(r"[IVX]+\.?", line) or (blank and line in ("A", "I", "O")):
            if heads:
                yield heads, body
            heads, body = [h.strip().lower() for h in line.split(";") if h.strip()], []
        elif heads:
            body.append(line)
        blank = not line
    if heads:
        yield heads, body


def paragraphs(lines):
    out, cur = [], []
    for line in lines:
        if line:
            cur.append(line)
        elif cur:
            out.append(cur)
            cur = []
    if cur:
        out.append(cur)
    return out


def part_of_speech(line):
    head = re.sub(r"\[.*", "", line)
    head = head.split("Etym:")[0]
    after = head.split(",", 1)[1] if "," in head else ""
    best = None
    for rx, pos in POS_MAP:
        m = rx.search(after)
        if m and (best is None or m.start() < best[0]):
            best = (m.start(), pos)
    return best[1] if best else None


def split_quote(lines):
    """Splits a sense paragraph into the definition and its quotations [(text, author)]."""
    text_lines, quotes, cur = [], [], []
    in_quote = False
    for i, line in enumerate(lines):
        if not in_quote and i and re.search(r"[.;:\]]$|\.\"$", lines[i - 1]) and re.match(r"^[A-Z\"'.]", line) and not re.match(r"^(See|Cf|Specif|Hence|Also|Called|Written)\b", line):
            in_quote = True
        if not in_quote:
            text_lines.append(line)
            continue
        cur.append(line)
        joined = " ".join(cur)
        m = AUTHOR.match(joined)
        if m and len(m.group(1)) > 15:
            quotes.append((m.group(1).strip(), m.group(2).strip()))
            cur = []
    return " ".join(text_lines), quotes


def parse(path):
    """Returns a list of {heads, word, pos, etym, senses: [{text, labels, field, quotes}], syn, note, runons}."""
    out = []
    for heads, lines in blocks(path):
        ps = paragraphs(lines)
        if not ps:
            continue
        first = " ".join(ps[0])
        entry = {
            "heads": heads,
            "pos": part_of_speech(first),
            "etym": None,
            "senses": [],
            "syn": None,
            "runons": [],
        }
        m = re.search(r"Etym:\s*\[(.*?)\]\s*(?=$|[A-Z(])", first) or re.search(r"Etym:\s*\[(.*)\]", first)
        if m:
            entry["etym"] = " ".join(m.group(1).split())
        mode = None
        rest = ps[1:]
        # a few entries put the definition on the head line
        for p in rest:
            line = p[0]
            text = " ".join(p)
            for r in RUNON.finditer(text):
                entry["runons"].append((plain(r.group(1)), {"n": "noun", "a": "adjective", "adv": "adverb"}.get(r.group(2), "verb")))
            if line.startswith("Syn."):
                body = re.sub(r"^Syn\.\s*(?:--)?\s*", "", text)
                entry["syn"] = re.split(r"\s--\s(?=[A-Z][A-Za-z\"*]+,)", body)[0].strip()
                mode = "syn"
                continue
            if line.startswith("Note:"):
                mode = "note"
                continue
            if mode == "syn" and not NUMBERED.match(line) and not line.startswith("Defn:"):
                continue
            field = None
            nm = NUMBERED.match(line)
            if nm:
                p = [nm.group(2)] + p[1:]
            elif line.startswith("Defn:"):
                p = [line[5:].strip()] + p[1:]
            elif LETTERED.match(line):
                p = [LETTERED.match(line).group(2)] + p[1:]
            elif FIELD.match(line):
                pass
            else:
                continue
            mode = "sense"
            fm = FIELD.match(p[0])
            if fm:
                field = fm.group(1).strip()
                p = [p[0][fm.end():]] + p[1:]
            if not " ".join(p).strip():
                entry["_field"] = field
                continue
            text, quotes = split_quote([x for x in p if x])
            text = re.sub(r"\s*--\s+[A-Z][A-Za-z\"*`'\- ]+?,\s+(?:n|a|adv|v\. ?[ti])\..*$", "", text)
            labels = [m.group(1) for m in LABEL.finditer(text)]
            clean = re.sub(r"\s*\[[^\]]*\]", "", text).strip()
            if not clean:
                continue
            entry["senses"].append({"text": " ".join(clean.split()), "labels": labels, "field": field or entry.pop("_field", None), "quotes": quotes})
        entry.pop("_field", None)
        out.append(entry)
    return out
