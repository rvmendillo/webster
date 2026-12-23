"""Finds example sentences and reading passages in public-domain books (Project Gutenberg texts, as filtered to
public-domain works by the Common Pile project).

One pass over the books keeps, for each wanted word, the most readable sentences that use it. A later step
(sentences.py) compares them with the definitions and keeps those that show the meaning.
"""
import collections
import csv
import gzip
import heapq
import itertools
import json
import re
import zlib

WORD = re.compile(r"[A-Za-z]+(?:['’-][A-Za-z]+)*")
SPLIT = re.compile(r"(?<=[a-z,;0-9)][.!?])[\"”’]?\s+(?=[\"“‘]?[A-Z])")
TITLES = re.compile(r"\b(?:Mr|Mrs|Dr|St|Messrs|Prof|Rev|Hon|Capt|Col|Gen|Lieut|Sergt|Jr|Sr|Esq|vol|chap|fig|No|pp|p|i\.e|e\.g|etc|viz|cf)\.\s")
ARCHAIC = {"thou", "thee", "thy", "thine", "hath", "doth", "ye", "hast", "dost", "wilt", "shalt", "art", "unto", "quoth", "saith", "wherefore"}
ODD = re.compile(r"[\[\]{}<>|=*_#~^\\/+@%0-9]|--|\.\.|\b[A-Z]{3,}\b|\s-\s|\.[a-z]|[^\x20-\x7e“”‘’—–éèêçàâîôûäöüëïñæœ]")
PER_WORD = 14
GOOD_ENOUGH = -1.5  # a word whose sentences all score better than this is not searched for any more
PASSAGES = 1500
LONGEST_PARAGRAPH = 6000


def catalog(path):
    """{book id: (title, author, year the author died or None, subject class)} for English books."""
    csv.field_size_limit(10 ** 9)
    out = {}
    with gzip.open(path, "rt", encoding="utf-8", newline="") as f:
        for r in csv.DictReader(f):
            if r["Type"] != "Text" or "en" not in r["Language"]:
                continue
            first = r["Authors"].split(";")[0].strip()
            years = re.search(r",?\s*(?:active\s*)?(?:(\d{3,4})\??\s*)?-\s*(?:(\d{3,4})\??)?(?:\s+BCE?)?(?=\s*(?:\[|$))", first)
            name = first[: years.start()] if years else re.sub(r"\s*\[[^\]]*\]$", "", first)
            name = re.sub(r"\s*\([^)]*\)", "", name).strip(" ,")
            if "," in name:
                last, rest = name.split(",", 1)
                name = f"{rest.strip().split(',')[0]} {last.strip()}"
            title = " ".join(re.split(r"[\r\n]|; Or|: ", r["Title"])[0].split())
            out[r["Text#"]] = (title, name, int(years.group(2)) if years and years.group(2) else None, r["LoCC"].split(";")[0].strip())
    return out


def lines(path):
    """The lines of a gzip file, read in large pieces."""
    d, rest = zlib.decompressobj(31), b""
    with open(path, "rb") as f:
        while True:
            piece = f.read(1 << 22)
            if not piece:
                break
            while piece:
                rest += d.decompress(piece)
                piece = d.unused_data
                if piece:
                    d = zlib.decompressobj(31)
            *whole, rest = rest.split(b"\n")
            yield from whole
    if rest:
        yield rest


INSIDE = re.compile(rb"(?<=[a-z,;] )[A-Za-z][a-z]+")


def letters(path, limit):
    """How often each word starts with a small letter and with a capital inside sentences of the first books of a file: ({word: n}, {word: n})."""
    small, capital = collections.Counter(), collections.Counter()
    for raw in itertools.islice(lines(path), limit):
        for word, n in collections.Counter(INSIDE.findall(raw)).items():
            (small if word.islower() else capital)[word.lower().decode()] += n
    return small, capital


def readable(words, target_at, easy, sentence):
    """A rough score: short of hard words, names and old-fashioned grammar, and neither short nor long."""
    hard = sum(1 for i, w in enumerate(words) if i != target_at and w.lower() not in easy)
    names = sum(1 for i, w in enumerate(words[1:], 1) if w[0].isupper() and w != "I" and i != target_at)
    old = sum(1 for w in words if w.lower() in ARCHAIC)
    size = len(sentence)
    return -1.0 * hard - 0.5 * names - 1.5 * old - abs(size - 105) / 60


def harvest(source, target, wanted, easy, books, limit=None):
    """Reads one file of books. wanted: {word form: headword}. Writes the best sentences and passages as JSON lines."""
    best, passages = {}, []
    wanted = dict(wanted)
    forms_of = {}
    for form, head in wanted.items():
        forms_of.setdefault(head, []).append(form)
    count = stories = 0
    for raw in lines(source):
        if not raw:
            continue
        book = json.loads(raw)
        known = books.get(book["id"])
        if known is None:
            continue
        title, author, died, subject = known
        if died is not None and died < 1790 or subject[:2] in ("BS", "AE", "Z", "AP", "ML", "M") or not author:
            continue
        count += 1
        if limit and count > limit:
            break
        story = subject[:2] in ("PR", "PS", "PZ") and stories < 1200
        stories += story
        for paragraph in re.split(r"\n\s*\n", book["text"]):
            if not 50 <= len(paragraph) <= LONGEST_PARAGRAPH:
                continue
            if wanted.keys().isdisjoint(WORD.findall(paragraph)):
                continue
            p = " ".join(paragraph.split())
            found = [m for m in WORD.finditer(p) if m.group() in wanted]
            if story and 420 <= len(p) <= 800:
                heads = {}
                for m in found:
                    heads.setdefault(wanted[m.group()], (m.start(), m.end() - m.start()))
                if len(heads) >= 4 and p[-1] in ".!?”\"" and p[0].isupper() and not ODD.search(p):
                    words = WORD.findall(p)
                    hard = sum(1 for w in words if w.lower() not in easy and w not in wanted)
                    names = sum(1 for w in words if w[0].isupper()) / len(words)
                    old = sum(1 for w in words if w.lower() in ARCHAIC)
                    if 75 <= len(words) <= 135 and hard <= 3 and names < 0.12 and not old:
                        item = (round(len(heads) - hard - 10 * names, 2), book["id"], p, [[h, a, n] for h, (a, n) in heads.items()])
                        (heapq.heappush if len(passages) < PASSAGES else heapq.heappushpop)(passages, item)
            masked = TITLES.sub(lambda m: m.group().replace(".", "\x00"), p)
            at = 0
            for s in SPLIT.split(masked):
                start = masked.index(s, at)
                at = start + len(s)
                while found and found[0].start() < start:
                    found.pop(0)
                here = [m for m in found if m.start() < at]
                if not here or not 45 <= len(s) <= 210:
                    continue
                s = s.replace("\x00", ".").strip()
                lead = p.index(s, max(0, start - 2))
                if not s[0].isupper() or s[-1] not in ".!?" or ODD.search(s) or s.count('"') % 2 or s.count("“") != s.count("”") or s.count("(") != s.count(")"):
                    continue
                words = WORD.findall(s)
                if len(words) < 7:
                    continue
                for m in here:
                    head = wanted.get(m.group())
                    k = m.start() - lead
                    if head is None:
                        continue
                    index = len(WORD.findall(s[:k]))
                    if k < 0 or index >= len(words) or words[index] != m.group():
                        continue
                    item = (round(readable(words, index, easy, s), 2), book["id"], s, k, len(m.group()))
                    heap = best.setdefault(head, [])
                    if len(heap) < PER_WORD:
                        heapq.heappush(heap, item)
                    elif item > heap[0]:
                        heapq.heappushpop(heap, item)
                    if len(heap) == PER_WORD and heap[0][0] >= GOOD_ENOUGH:
                        for form in forms_of.pop(head, ()):
                            wanted.pop(form, None)
    with gzip.open(target, "wt", encoding="utf-8", compresslevel=5) as f:
        for head in sorted(best):
            f.write(json.dumps([head, sorted(best[head], reverse=True)], ensure_ascii=False) + "\n")
        for item in sorted(passages, reverse=True):
            f.write(json.dumps(["", item], ensure_ascii=False) + "\n")
    return count
