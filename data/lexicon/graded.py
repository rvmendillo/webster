"""Words graded by the levels of the Common European Framework (CEFR), and what the exams of several countries expect."""
import csv
import re

LEVELS = ["A1", "A2", "B1", "B2", "C1", "C2"]
KINDS = ["words", "level", "natives"]
COMMON = 5000
# The words known of the 5,000 commonest, from which each level starts (Milton and Alexiou, 2009; halfway where their ranges leave a gap).
SIZES = [0, 1500, 2625, 3250, 3750, 4500]


def read_levels(paths, heads, word_of):
    """{word: 1 for A1 to 6 for C2}: the lowest level that a list gives to any use or form of the word."""
    out = {}
    for path in paths:
        with open(path, encoding="utf-8-sig", newline="") as f:
            for row in csv.DictReader(f):
                for spelling in re.split(r"\s*/\s*", row["headword"].strip()):
                    w = spelling if spelling in heads else word_of.get(spelling)
                    if w in heads:
                        out[w] = min(out.get(w, 9), LEVELS.index(row["CEFR"]) + 1)
    return out


def read_exams(path):
    """The rows of data/exams.tsv: country, exam, kind, value, note, source."""
    out = []
    with open(path, encoding="utf-8") as f:
        for line in f:
            if line.strip() and not line.startswith("#"):
                country, name, kind, value, note, url = line.rstrip("\n").split("\t")
                out.append((country, name, KINDS.index(kind), LEVELS.index(value) + 1 if kind == "level" else int(value), note, url))
    return out
