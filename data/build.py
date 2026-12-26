#!/usr/bin/env python3
# /// script
# requires-python = ">=3.12"
# dependencies = ["numpy==2.5.5", "onnxruntime==1.32.0", "tokenizers==0.22.2", "msgpack==1.2.4", "orjson==3.13.0"]
# ///
"""Builds the word database, data/lexicon.sqlite.xz, from the sources listed in data/sources.json.

    uv run data/build.py                 build everything (10 GB of downloads, about 40 minutes)
    uv run data/build.py --again words   compute this step and the ones after it again

Steps are kept in data/.cache, downloads in data/.downloads. Neither is in git. The finished file is.
"""
import argparse
import collections
import concurrent.futures
import gc
import hashlib
import json
import lzma
import os
import pickle
import subprocess
import sys
import time
import urllib.request

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
os.environ.setdefault("OPENBLAS_NUM_THREADS", "2")

from lexicon import (books, difficulty, embed, families, fields, flags, frequency, gaps, graded, headwords, inflect, lists, oewn, options,  # noqa: E402
                     passages, pseudowords, roots, sentences, senses, webster1913, wiktionary, writer)

VERSION = "2026.12"
BOOK_FILES = 15
STEPS = ["extract", "letters", "pool", "words", "harvest", "senses", "families", "levels", "options", "near", "sentences", "context", "passages"]


def fetch(source, folder):
    """Downloads a source when it is not there yet, and checks it."""
    path = os.path.join(folder, source["file"])
    if not os.path.exists(path):
        os.makedirs(os.path.dirname(path), exist_ok=True)
        print("download", source["name"], flush=True)
        urllib.request.urlretrieve(source["url"], path + ".part")
        os.replace(path + ".part", path)
    if source["sha256"]:
        with open(path, "rb") as f:
            found = hashlib.file_digest(f, "sha256").hexdigest()
        if found != source["sha256"]:
            sys.exit(f"{path}: the checksum is {found}, expected {source['sha256']}")
    return path


def fetch_books(folder):
    out = []
    for n in range(BOOK_FILES):
        path = os.path.join(folder, "books", f"part-{n:04d}.gz")
        if not os.path.exists(path):
            os.makedirs(os.path.dirname(path), exist_ok=True)
            url = f"https://huggingface.co/datasets/common-pile/project_gutenberg_filtered/resolve/main/project_gutenberg-dolma-{n:04d}.json.gz"
            subprocess.run(["curl", "-sSfL", "--retry", "4", "-o", path + ".part", url], check=True)
            os.replace(path + ".part", path)
        out.append(path)
    return out


class Build:
    def __init__(self, downloads, cache, again):
        self.downloads, self.cache = downloads, cache
        self.redo = set(STEPS[STEPS.index(again):]) if again else set()
        self.memory, self.start = {}, time.time()
        os.makedirs(cache, exist_ok=True)
        with open(os.path.join(HERE, "sources.json"), encoding="utf-8") as f:
            self.sources = json.load(f)["sources"]

    def path(self, source):
        return fetch(next(s for s in self.sources if s["id"] == source), self.downloads)

    def step(self, name):
        """The result of a step: from memory, from the cache, or computed now."""
        if name in self.memory:
            return self.memory[name]
        path = os.path.join(self.cache, name + ".pickle")
        if os.path.exists(path) and name not in self.redo:
            with open(path, "rb") as f:
                out = pickle.load(f)
        else:
            t = time.time()
            out = getattr(self, name)()
            with open(path + ".new", "wb") as f:
                pickle.dump(out, f, protocol=5)
            os.replace(path + ".new", path)
            self.redo.discard(name)
            print(f"{name}: {time.time() - t:.0f} s", flush=True)
        self.memory[name] = out
        return out

    def meanings(self):
        s = self.step("senses")
        s.pool = self.step("pool")
        return s

    def chooser(self):
        """The Options object, with the senses to test that the options step picked."""
        (head_of, _), levels = self.step("families"), self.step("levels")
        return options.Options(self.meanings(), head_of, self.words_of_forms(), self.vectors(), levels["difficulty"], self.step("pool").synsets, levels["offensive"], self.step("options"))

    def words_of_forms(self):
        """{form or variant: its word}, with the irregular ones: "went" leads to "go"."""
        out = {t: w for w, kinds in self.step("levels")["forms"].items() for ts in kinds.values() for t in ts}
        return out | self.step("words")[2]

    def vectors(self):
        if "vectors" not in self.memory:
            self.memory["vectors"] = embed.Vectors(os.path.join(self.cache, "vectors"), self.path("minilm"), self.path("minilm-tokenizer"))
        return self.memory["vectors"]

    # The steps

    def extract(self):
        target = os.path.join(self.cache, "wiktionary.jsonl.gz")
        if not os.path.exists(target):
            wiktionary.extract(self.path("wiktionary"), target)
        return target

    def letters(self):
        """{word: (uses with a small first letter, uses with a capital)} in part of the books, to tell "york" from York. The total is under ""."""
        with concurrent.futures.ProcessPoolExecutor(embed.WORKERS) as workers:
            parts = list(workers.map(books.letters, fetch_books(self.downloads), [250] * BOOK_FILES))
        small, capital = (sum((p[i] for p in parts), collections.Counter()) for i in (0, 1))
        out = {w: (small[w], capital[w]) for w in small.keys() | capital.keys() if small[w] + capital[w] >= 5}
        return out | {"": (small.total(), capital.total())}

    def frequency(self):
        """How often each word itself is used, without names and other words that share its spelling."""
        counts = senses.sense_counts(self.path("wordnet3"))
        tagged = {w: sum(counts.get(s["id"], 0) for e in es for s in e["senses"]) for w, es in self.step("pool").oewn.items()}
        return frequency.Frequency(self.step("pool"), self.step("letters"), tagged)

    def pool(self):
        entries, synsets = oewn.parse(self.path("oewn"))
        out = headwords.Pool(entries, synsets, lists.enable(self.path("enable")), lists.twelve_dicts(self.path("12dicts")), lists.enable(self.path("yawl")),
                             lists.wordfreq(self.path("wordfreq")), wiktionary.read(self.step("extract")), webster1913.parse(self.path("webster1913")))
        out.paradigm = {k: dict(v) for k, v in out.paradigm.items()}
        headwords.candidates(out)  # gives words like "Aaronic" their entry of 1913; done here, so that a build that goes on from saved steps has it too
        return out

    def words(self):
        """{word: set}, {variant spelling: word}, {inflected form or variant: word}, {word: all its spellings}."""
        pool = self.step("pool")
        chosen, _ = headwords.candidates(pool)
        variants = headwords.fold_variants(pool, chosen, families.read_pairs(os.path.join(HERE, "apart.txt")), families.read_pairs(os.path.join(HERE, "same.txt")))
        spelled = collections.defaultdict(list)
        for w in chosen:
            spelled[variants.get(w, w)].append(w)
        empty = {w for w, all_spellings in spelled.items() if not senses.has_meaning(pool, all_spellings)}
        variants = {v: h for v, h in variants.items() if h not in empty}
        heads = {w: t for w, t in chosen.items() if w in spelled and w not in empty}
        # a spelling of a common set gives its headword the same set
        for v, h in variants.items():
            heads[h] = min(heads[h], chosen[v])
        forms = {}
        for f, lemmas in pool.inflected.items():
            if f not in heads:
                found = [variants.get(x, x) for x in lemmas if variants.get(x, x) in heads]
                if found:
                    forms[f] = max(found, key=lambda x: (pool.zipf.get(x, 0), x))
        forms.update(variants)
        spellings = collections.defaultdict(list)
        for w in heads:
            spellings[w].append(w)
        for v, h in sorted(variants.items()):
            spellings[h].append(v)
        return heads, variants, forms, dict(spellings)

    def harvest(self):
        pool, (heads, _, forms, _) = self.step("pool"), self.step("words")
        z = pool.zipf
        easy = {w for w, x in z.items() if x >= 3.6}
        wanted = {w: w for w in heads if z.get(w, 0) < 4.6}
        wanted.update({f: h for f, h in forms.items() if z.get(h, 0) < 4.6 and z.get(f, 0) < 4.6})
        for f, h in list(wanted.items()):
            if f[0].islower():
                wanted.setdefault(f.capitalize(), h)
        lists_path = os.path.join(self.cache, "wanted.pickle")
        with open(lists_path, "wb") as f:
            pickle.dump((wanted, easy), f, protocol=5)
        jobs, out = [], []
        for n, source in enumerate(fetch_books(self.downloads)):
            target = os.path.join(self.cache, f"books-{n:04d}.jsonl.gz")
            out.append(target)
            if not os.path.exists(target):
                jobs.append([sys.executable, os.path.abspath(__file__), "--harvest", source, target, lists_path, self.path("gutenberg-catalog")])
        running = []
        while jobs or running:
            while jobs and len(running) < embed.WORKERS:
                running.append(subprocess.Popen(jobs.pop(0)))
            time.sleep(1)
            for p in [p for p in running if p.poll() is not None]:
                running.remove(p)
                if p.returncode:
                    sys.exit("a book file could not be read")
        return out

    def senses(self):
        """The ranked meanings of every word, and what families and options need to know about them."""
        pool, (heads, variants, _, _) = self.step("pool"), self.step("words")
        s = senses.Senses(pool, heads, variants, senses.sense_counts(self.path("wordnet3")))
        s.resolve_synonyms()
        self.vectors().add(s.texts())
        s.rank(self.vectors(), senses.read_meanings(os.path.join(HERE, "meanings.tsv")))
        s.group(self.vectors())
        return s

    def families(self):
        pool, (heads, _, forms, _), s = self.step("pool"), self.step("words"), self.meanings()
        runons = [(h, r) for es in pool.old.values() for e in es for h in e["heads"] for r, _ in e["runons"] if r in heads and h in heads and r != h]
        f = families.Families(heads, pool, s, forms, self.vectors(), families.read_pairs(os.path.join(HERE, "apart.txt"))).build(runons)
        return f.heads_of_families(heads), {w: f.why[w] for w in f.parent}

    def levels(self):
        """Difficulty, frequency, subject and offensive words."""
        pool, (heads, _, forms, spellings), s, (head_of, _) = self.step("pool"), self.step("words"), self.meanings(), self.step("families")
        every_form = collections.defaultdict(set)
        for w in heads:
            every_form[w].add(w)
        for f, h in forms.items():
            every_form[h].add(f)
        frequent = self.frequency()
        model = difficulty.Difficulty(pool, s, head_of, every_form, frequent)
        with open(os.path.join(HERE, "difficulty.json")) as f:
            weights = json.load(f)
        words = sorted(heads)
        hard, zipf = model.predict(words, weights), np.array([model.zipf(w) for w in words])
        evidence = np.array([frequent.evidence(w) for w in words])
        zipf = np.where(zipf > 0.1, np.clip(zipf, 0.11, np.maximum(0.11, difficulty.usual_frequency(hard, zipf, evidence >= 2) + 0.2)), 0)
        useful = difficulty.usefulness(hard, zipf, evidence, np.array([heads[w] for w in words]))
        table = lambda values: dict(zip(words, map(float, values)))
        subject = fields.Fields(pool, s, self.vectors())
        # "graver" is a tool, but in a book it is nearly always "more grave"
        borrowed = {w for w in heads if headwords.base_of(pool, w) and frequent.word(w) < frequent.spelling(w) - 0.3}
        bad = {w for w in heads if flags.offensive(w, s.all[w], [e for x in spellings[w] for e in pool.wikt.get(x, [])])}
        return {"difficulty": table(hard), "zipf": table(zipf), "useful": table(useful), "field": subject.assign(words),
                "field_given": {w for w in words if subject.given(w) is not None}, "offensive": bad, "borrowed": borrowed,
                "forms": inflect.table(pool, s, spellings)}

    def sentences(self):
        """{word: [[sense, text, start, length, source, credit, fit], ...]}"""
        pool, (heads, _, forms, spellings), s, levels = self.step("pool"), self.step("words"), self.meanings(), self.step("levels")
        (head_of, _), (tested, _) = self.step("families"), self.step("options")
        harsh = levels["offensive"] | {f for f, h in forms.items() if h in levels["offensive"]}
        known = self.spelt()
        finder = sentences.Sentences(pool, s, forms, spellings, known)
        attached = {w: [x for x in finder.attached(w) if flags.decent(x[1], harsh, x[1][x[2]:x[2] + x[3]].lower())] for w in heads}
        extra = {w: [x for x in finder.from_wiktionary(w) if flags.decent(x[2], harsh, x[2][x[3]:x[3] + x[4]].lower())] for w in heads}
        wanted = {}
        for w in heads:
            have = sum(1 for x in attached[w] if len(books.WORD.findall(x[1])) >= 7) + len(extra[w])
            wanted[w] = (3 if have >= 4 else 6) if head_of[w] == w else (0 if have else 2)
        catalog = self.path("gutenberg-catalog")
        raw, paragraphs = sentences.from_books(self.step("harvest"), wanted, 24, {b for b, x in books.catalog(catalog).items() if "dictionary" in x[0].lower()})
        name = book_names(catalog)
        for w, xs in raw.items():
            if w in levels["borrowed"]:
                xs = [x for x in xs if x[2][x[3]:x[3] + x[4]].lower() != w]
            raw[w] = [x for x in xs if flags.decent(x[2], harsh, x[2][x[3]:x[3] + x[4]].lower()) and sentences.good(x[2]) and sentences.stands_alone(*x[2:5], w)
                      and sentences.readable(x[2], known)]
        texts = {sentences.gap(x[1], x[2], x[3]) for xs in attached.values() for x in xs}
        texts |= {sentences.gap(x[2], x[3], x[4]) for xs in extra.values() for x in xs} | {x[0] for xs in extra.values() for x in xs}
        texts |= {sentences.gap(x[2], x[3], x[4]) for xs in raw.values() for x in xs}
        print("sentences to compare:", len(texts), flush=True)
        self.vectors().add(texts)
        out = {}
        for w in sorted(heads):
            kind_of = lambda text, start, length: gaps.form_of_gap(text, start, length, w, levels["forms"].get(w, {}))
            found = sentences.choose(s.all[w], tested[w], attached[w], extra[w], raw.get(w, []), name, self.vectors(), self.doubtful, kind_of)
            out[w] = sentences.trim(found, tested[w])
        return out, paragraphs

    def spelt(self):
        """Every spelling of today, in small letters. Wiktionary's own list is left out: it has "vp" and "deliuer"."""
        pool, (heads, variants, forms, _) = self.step("pool"), self.step("words")
        return {x.lower() for part in (heads, variants, forms, self.words_of_forms(), pool.enable, pool.yawl) for x in part}

    def doubtful(self, spelling):
        return sentences.scan_error(spelling, self.step("pool").zipf)

    def options(self):
        """({word: the meaning to test}, {word: the piece of its definition that gives it away})"""
        (head_of, _), levels = self.step("families"), self.step("levels")
        o = options.Options(self.meanings(), head_of, self.words_of_forms(), None, levels["difficulty"], self.step("pool").synsets, levels["offensive"])
        return o.sense, o.leak

    def near(self):
        """({word: (wrong options, how its definition gives it away)}, {word: wrong options when its opposite is asked})"""
        (heads, *_), levels, o = self.step("words"), self.step("levels"), self.chooser()
        o.prepare([w for w in heads if w not in levels["offensive"]])
        opposites = {}
        for w in sorted(heads):
            others = [x for x in (o.word(y) for y in sorted(o.senses.all[w][o.sense[w]]["ants"])) if x in heads and o.sense[x] is not None]
            if others and w not in levels["offensive"]:
                opposites[w] = others
        rng = np.random.default_rng(8)
        return options.find_all(o, list(heads), embed.WORKERS), {w: o.against(w, others, rng) for w, others in opposites.items()}

    def context(self):
        """({(word, number of the sentence): (form, wrong words for the gap)}, {word: sentences where it makes no sense})"""
        (heads, *_), s, (head_of, _), levels = self.step("words"), self.meanings(), self.step("families"), self.step("levels")
        o, (found, _) = self.chooser(), self.step("sentences")
        o.prepare([w for w in heads if w not in levels["offensive"]])
        forms, items, keys = levels["forms"], [], []
        for w in sorted(heads):
            for k, (sense, text, start, length, source, credit, fit) in enumerate(found[w]):
                kind = gaps.form_of_gap(text, start, length, w, forms.get(w, {}))
                i = sense if sense is not None else o.sense[w]
                items.append((w, s.all[w][i]["pos"] if i is not None else None, sentences.gap(text, start, length), kind, fit, text))
                keys.append((w, k))
        c = gaps.ContextOptions(o, self.vectors(), forms, levels["difficulty"], head_of)
        good = [n for n, x in enumerate(items) if gaps.usable(x[5], x[4], x[3]) and x[0] not in levels["offensive"]
                and not options.own_pieces(x[2], x[0], o.head_of, o.forms)]  # a relative elsewhere in the sentence gives the gap away
        wrong = dict(zip(good, c.for_sentences([items[n][:4] for n in good])))
        clear = [(items[n][0], items[n][5], items[n][1], items[n][2], items[n][3], items[n][4]) for n in good if items[n][4] >= 0.3 and len(items[n][5]) <= 150]
        misuse = c.misuses([w for w in sorted(heads) if found[w] and w not in levels["offensive"]], clear)
        return {keys[n]: (items[n][3], wrong.get(n, [])) for n in range(len(items))}, misuse

    def passages(self):
        (heads, _, forms, _), (head_of, _), levels, (_, raw) = self.step("words"), self.step("families"), self.step("levels"), self.step("sentences")
        harsh = levels["offensive"] | {f for f, h in forms.items() if h in levels["offensive"]}
        found = passages.candidates(raw, heads.keys() - levels["borrowed"], head_of, levels["difficulty"], levels["forms"], harsh, gaps.form_of_gap, book_names(self.path("gutenberg-catalog")), self.doubtful)
        chosen, used = passages.choose(found, head_of, 4000)
        print("passages:", len(found), "found,", len(chosen), "chosen, covering", len(used), "word families", flush=True)
        return chosen

    def exams(self, heads, hard):
        """What exams expect, and how many Core words native speakers know: [(country, name, kind, value, lowest 5%, highest 5%, note, source)]."""
        with open(os.path.join(HERE, "difficulty.json")) as f:
            natives = json.load(f)["natives"]
        core = [hard[w] for w, tier in heads.items() if tier == headwords.CORE]
        rows = [(*row[:4], None, None, *row[4:]) for row in graded.read_exams(os.path.join(HERE, "exams.tsv"))]
        for age, abilities in natives.items():
            low, middle, high = (round(difficulty.known(a, core) * len(core)) for a in abilities)
            rows.append(("United States", f"{age}-year-olds", graded.KINDS.index("natives"), middle, low, high, "Native speakers who took part in a study in 2016.",
                         "https://www.frontiersin.org/articles/10.3389/fpsyg.2016.01116/full"))
        return rows

    def write(self, target):
        pool, (heads, variants, forms, spellings), s, (head_of, _), levels = (self.step(x) for x in ("pool", "words", "senses", "families", "levels"))
        o, (near, against), (found, _), (context, misuse) = self.chooser(), self.step("near"), self.step("sentences"), self.step("context")
        for w in heads:
            for x in s.all[w]:
                x["gloss"] = senses.styled(x["gloss"])
                x["brief"] = options.cut_length(x["gloss"])
                members = {m for m in (o.lemmas[x["synset"]] if x["synset"] else ()) if m in heads}
                x["syn_words"] = members | {t for t in (variants.get(y, y) for y in x["syns"]) if t in heads}
                x["ant_words"] = {t for t in (variants.get(y, y) for y in x["ants"]) if t in heads}
        levels_of = graded.read_levels([self.path("cefrj"), self.path("octanove")], heads, self.words_of_forms())
        rows = roots.read(os.path.join(HERE, "roots.tsv"))
        made_up = pseudowords.read(os.path.join(HERE, "pseudowords.txt"))
        meta = writer.write(target, {
            "heads": heads, "head_of": head_of, "zipf": levels["zipf"], "useful": levels["useful"], "difficulty": levels["difficulty"], "field": levels["field"],
            "field_given": levels["field_given"], "field_names": fields.FIELDS, "offensive": levels["offensive"], "sources": self.sources,
            "senses": s.all, "test": {w: o.sense[w] for w in heads}, "near": near, "against": against, "misuse": misuse,
            "examples": {w: [(*x, *context[(w, k)]) for k, x in enumerate(found[w])] for w in heads},
            "source_bits": {w: headwords.source_bits(pool, spellings[w]) for w in heads}, "forms": levels["forms"],
            "ipa": {w: x for w in heads if (x := pronunciation(pool, spellings[w]))}, "origin": {w: x for w in heads if (x := origin(pool, w, spellings[w], head_of))},
            "old_entries": {w: x for w in heads if (x := writer.old_entry([e for y in spellings[w] for e in pool.old.get(y, []) if e["heads"][0] in spellings[w]]))},
            "roots": rows, "word_roots": roots.link(rows, heads, variants, head_of), "passages": self.step("passages"), "pseudowords": made_up,
            "cefr": levels_of, "exams": self.exams(heads, levels["difficulty"]),
        }, VERSION)
        known = {w.lower() for w in pool.spelt} | pool.enable | pool.yawl | {w.lower() for w in pool.zipf} | {w.lower() for w in pool.old} | set(pool.oewn)
        common = {w for w, z in pool.zipf.items() if z >= 1.5} | pool.enable
        wrong = pseudowords.problems(made_up, known, common)
        if wrong:
            sys.exit(f"these made-up words exist or nearly exist: {wrong}")
        return meta


def book_names(path):
    catalog = books.catalog(path)

    def name(book):
        title, author, _, _ = catalog[book]
        return f"{author}, {title if len(title) <= 80 else title[:77].rsplit(' ', 1)[0] + '…'}"
    return name


def pronunciation(pool, spelled):
    for w in spelled:
        for e in pool.wikt.get(w, []):
            if e.get("i"):
                return e["i"]
        for e in pool.oewn.get(w, []):
            if e["ipa"]:
                return "/" + (e["ipa"].get("US") or next(iter(e["ipa"].values()))).strip("/") + "/"
    return None


def origin(pool, w, spelled, head_of):
    if head_of[w] != w:
        return None
    for x in spelled:
        for e in pool.wikt.get(x, []):
            text = e.get("o")
            if text and len(text) > 12:
                if len(text) > 240:
                    cut = text.rfind(". ", 60, 240)
                    text = text[: cut + 1] if cut > 0 else text[:237].rsplit(" ", 1)[0].rstrip(",;(") + "…"
                return text
    return None


def main():
    p = argparse.ArgumentParser()
    p.add_argument("--downloads", default=os.path.join(HERE, ".downloads"))
    p.add_argument("--cache", default=os.path.join(HERE, ".cache"))
    p.add_argument("--again", choices=STEPS, help="compute this step and the later ones again")
    p.add_argument("--only", choices=STEPS, help="stop after this step")
    p.add_argument("--harvest", nargs=4, metavar=("SOURCE", "TARGET", "WANTED", "CATALOG"), help=argparse.SUPPRESS)
    p.add_argument("--no-xz", action="store_true", help="leave out the slow compression")
    a = p.parse_args()
    gc.disable()
    if a.harvest:
        with open(a.harvest[2], "rb") as f:
            wanted, easy = pickle.load(f)
        n = books.harvest(a.harvest[0], a.harvest[1] + ".part", wanted, easy, books.catalog(a.harvest[3]))
        os.replace(a.harvest[1] + ".part", a.harvest[1])
        print(os.path.basename(a.harvest[1]), n, "books", flush=True)
        return
    b = Build(a.downloads, a.cache, a.again)
    if a.only:
        b.step(a.only)
        return
    target = os.path.join(HERE, "lexicon.sqlite")
    print(json.dumps(b.write(target), indent=1))
    if not a.no_xz:
        # a window as large as the file finds what far parts have in common
        shape = [{"id": lzma.FILTER_LZMA2, "preset": 9 | lzma.PRESET_EXTREME, "dict_size": 128 << 20}]
        with open(target, "rb") as f, lzma.open(target + ".xz", "wb", filters=shape) as g:
            while piece := f.read(1 << 22):
                g.write(piece)
        print("compressed:", os.path.getsize(target + ".xz") // 1_000_000, "MB")
    print(f"done in {time.time() - b.start:.0f} s")


if __name__ == "__main__":
    main()
