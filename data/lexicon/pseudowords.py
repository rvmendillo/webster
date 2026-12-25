"""Checks the made-up words of the level test (data/pseudowords.txt) against every spelling the sources know."""

LETTERS = "abcdefghijklmnopqrstuvwxyz"


def read(path):
    with open(path, encoding="utf-8") as f:
        return [w for line in f if not line.startswith("#") for w in line.split()]


def one_letter_away(w):
    out = {w[:i] + w[i + 1:] for i in range(len(w))}
    out |= {w[:i] + c + w[i + 1:] for i in range(len(w)) for c in LETTERS}
    out |= {w[:i] + c + w[i:] for i in range(len(w) + 1) for c in LETTERS}
    return out - {w}


def problems(words, known, common):
    """Words that exist, that are listed twice, or that differ by one letter from a word people meet."""
    out = [w for w in words if w in known]
    out += [w for w in set(words) if words.count(w) > 1]
    out += [w for w in words if one_letter_away(w) & common]
    return sorted(set(out))
