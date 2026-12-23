"""Chooses reading passages with several gaps, so that together they cover as many different words as possible."""
import collections
import re

from .books import WORD
from .flags import decent
from .sentences import stands_alone

GAPS = 6
NUMBER = re.compile(r"^(?:twen|thir|for|fif|six|seven|eigh|nine)ty\b")


def candidates(raw, heads, head_of, difficulty, forms, harsh_forms, form_of_gap, book_name, doubtful=lambda t: False):
    """Turns harvested paragraphs into passages with possible gaps. doubtful: whether a spelling is often a scanner's mistake."""
    out, seen = [], set()
    for score, book, text, found in raw:
        text = text.replace("’", "'").replace("‘", "'")
        if text[:60] in seen or not decent(text, harsh_forms, ""):
            continue
        seen.add(text[:60])
        gaps = []
        for w, start, length in found:
            if w not in heads or w in harsh_forms or w[0].isupper() or not stands_alone(text, start, length, w):
                continue
            b = difficulty[w]
            if not -3.6 <= b <= 1.6 or text[start].isupper() or NUMBER.match(w) or doubtful(text[start:start + length]):
                continue
            kind = form_of_gap(text, start, length, w, forms.get(w, {}))
            if kind == "variant":
                continue
            gaps.append((w, start, length, kind, b))
        if len(gaps) >= 4:
            out.append({"text": text, "credit": book_name(book), "gaps": gaps})
    return out


def choose(found, head_of, count, seed=3):
    """Greedy cover: each time the passage whose words were used least so far."""
    used = collections.Counter()
    out = []

    def gaps_of(p):
        best, spots = [], []
        for g in sorted(p["gaps"], key=lambda g: (used[head_of[g[0]]], -g[4])):
            h = head_of[g[0]]
            if any(h == head_of[x[0]] for x in best) or any(abs(g[1] - s) < 25 for s in spots):
                continue
            best.append(g)
            spots.append(g[1])
            if len(best) == GAPS:
                break
        return best

    def worth(gaps):
        # new words count most; harder words count more than easy ones
        return sum((1.0 + 0.25 * (g[4] + 3.6)) / (1 + 2 * used[head_of[g[0]]]) for g in gaps)

    pool = [(worth(gaps_of(p)), i) for i, p in enumerate(found)]
    import heapq
    heap = [(-v, i) for v, i in pool]
    heapq.heapify(heap)
    while heap and len(out) < count:
        value, i = heapq.heappop(heap)
        gaps = gaps_of(found[i])
        now = worth(gaps)
        if heap and now < -heap[0][0] - 1e-9:
            heapq.heappush(heap, (-now, i))
            continue
        if len(gaps) < 4:
            continue
        for g in gaps:
            used[head_of[g[0]]] += 1
        gaps.sort(key=lambda g: g[1])
        level = sorted(g[4] for g in gaps)
        out.append({"text": found[i]["text"], "credit": found[i]["credit"], "difficulty": level[len(level) // 2],
                    "gaps": [(g[0], g[1], g[2], g[3]) for g in gaps]})
    out.sort(key=lambda p: (p["difficulty"], p["text"]))
    return out, used
