"""Predicts how many people know a word.

The model was tuned once on published norms: the share of 220,000 people who know each of 62,000 words (Brysbaert,
Mandera, McCormick and Keuleers, 2019). The norms may not be passed on, so the repository holds only the numbers of the
fitted model (data/difficulty.json) and the database holds only its predictions. `fit` is run by hand, with the norms.

The norms leave out most of the rarest words, and a model that never saw them thinks they are better known than they are.
So the prediction for rare words is corrected with a random sample of them judged by hand (data/judged.tsv).
"""
import json
import math
import re

import numpy as np

KNOTS = [1.0, 1.7, 2.3, 2.9, 3.5, 4.2]
EASIEST, HARDEST = -10.0, 6.0
SLOPE = 0.95  # how sharply knowledge falls as words get harder, for most people
# How many of the 61,800 words of the norms native speakers of American English know at the ages of 20 and 60: the lowest 5%, the
# middle and the highest 5% (Brysbaert, Stevens, Mandera and Keuleers, 2016, table 4).
NATIVES = {"20": (27_100, 42_000, 51_700), "60": (35_100, 48_200, 56_400)}
LIST = 61_800
TECHNICAL = {"medicine", "anatomy", "chemistry", "biochemistry", "botany", "zoology", "biology", "geology", "mineralogy", "mathematics", "physics",
             "pathology", "pharmacology", "entomology", "ornithology", "ichthyology", "mycology", "linguistics", "grammar", "music", "heraldry",
             "nautical", "architecture", "law", "computing", "astronomy", "ecclesiastical", "Christianity", "Hinduism", "Islam", "Judaism"}


class Difficulty:
    def __init__(self, pool, senses, head_of, spellings, frequency):
        self.pool, self.senses, self.head_of, self.spellings, self.frequency = pool, senses, head_of, spellings, frequency
        best = {}
        for w, h in head_of.items():
            best[h] = max(best.get(h, 0.0), frequency.word(w))
        self.family_zipf = best

    def zipf(self, w):
        """Frequency of all spellings and inflected forms of a word together, on the Zipf scale (1 = once per 100 million words)."""
        return self.frequency.together(w, self.spellings[w])

    def parts(self, w):
        """The lower frequency of the two words a compound is made of, or 0: "waterfall" is easier than its frequency says."""
        z, best = self.pool.zipf, 0.0
        text = w.lower()
        cuts = [text.index("-")] if "-" in text else range(3, len(text) - 2)
        for i in cuts:
            a, b = text[:i], text[i:].lstrip("-")
            if len(b) >= 3 and a in z and b in z and (a in self.pool.separate and b in self.pool.separate or "-" in text):
                best = max(best, min(z[a], z[b]))
        return best

    def features(self, w):
        z, pool = self.zipf(w), self.pool
        senses = self.senses.all[w]
        family = self.family_zipf[self.head_of[w]]
        own = {"2of12": 0, "6of12": 0, "3esl": 0, "5d+2a": 0}
        for s in self.spellings[w]:
            for k in own:
                own[k] |= s in pool.twelve[k]
        parts = self.parts(w)
        topics = {t for s in senses[:2] for t in s["topics"]}
        x = [1.0, z] + [max(0.0, z - k) for k in KNOTS]
        x += [float(z == 0), family - z if family > z else 0.0, max(0.0, family - 3.0) if family > z else 0.0, float(self.head_of[w] != w)]
        x += [float(own[k]) for k in sorted(own)]
        x += [parts, float(parts > 0), len(w) / 10, (len(w) / 10) ** 2]
        x += [float(any(s in pool.oewn for s in self.spellings[w])), float(any(s in pool.enable for s in self.spellings[w])),
              float(any(s in pool.old for s in self.spellings[w])), math.log1p(len(senses)),
              float(w[0].isupper()), float(bool(topics & TECHNICAL)), float(bool(senses) and senses[0]["field"] in ("noun.plant", "noun.animal")),
              float("-" in w), float(bool(senses) and bool(set(senses[0]["tags"]) & {"obsolete", "archaic", "rare", "dated"}))]
        return x

    def rare(self, x):
        """How far a word is outside what the norms cover, from 0 to 1: rare and in none of the 12Dicts word lists."""
        listed = x[:, 12:16].max(axis=1)
        return np.clip((2.4 - x[:, 1]) / 1.2, 0, 1) * (1 - listed) * (1 - 0.6 * x[:, 11])

    @staticmethod
    def rare_features(x, easy):
        """The few features the correction for rare words uses. easy: the uncorrected prediction, as log odds of knowing."""
        return np.stack([np.ones(len(x)), easy, x[:, 1], x[:, 16], x[:, 9], x[:, 25], x[:, 27], x[:, 22]], axis=1)

    def predict(self, words, model):
        """Difficulty on the scale of the level test: 0 is known by half of adults, +1 is harder, -1 is easier (natural log of the odds)."""
        x = np.array([self.features(w) for w in words], dtype=np.float64)
        easy = x @ np.array(model["weights"])
        if "rare" in model:
            t = self.rare(x)
            easy = (1 - t) * easy + t * np.minimum(easy, self.rare_features(x, easy) @ np.array(model["rare"]))
        return np.clip(self.for_learners(-easy, x[:, 1]), EASIEST, HARDEST)

    @staticmethod
    def for_learners(hard, zipf):
        """Spreads the common words out. Nearly every native speaker knows them, so the norms cannot tell "house" from "backache", but a learner
        meets them in the order of their frequency. The step per unit of frequency is what tests of learners show (Milton, 2009); the CEFR word
        lists check the result."""
        common = np.clip((-hard - 3) / 1.5, 0, 1)
        return (1 - common) * hard + common * (-3.5 - 2.4 * np.maximum(0, zipf - 3.3))


def known(ability, hard):
    """The share of words of these difficulties that someone of this ability knows."""
    return float((1 / (1 + np.exp(-SLOPE * (ability - np.asarray(hard))))).mean())


def ability_for(share, hard):
    """The ability of someone who knows this share of the words."""
    low, high = EASIEST - 5, HARDEST + 5
    for _ in range(50):
        middle = (low + high) / 2
        low, high = (middle, high) if known(middle, hard) < share else (low, middle)
    return (low + high) / 2


def usual_frequency(hard, zipf, listed):
    """The frequency that goes with each difficulty: the median of the words that several dictionaries list, falling on beyond the hardest of them.

    A spelling that is met far more often than words so few people know owes its count to something else: a name, a foreign word, an abbreviation."""
    middles, medians = [], []
    for low in np.arange(-7.0, 0.5, 0.5):
        found = zipf[listed & (zipf > 0.1) & (hard >= low) & (hard < low + 0.5)]
        if len(found) >= 20:
            middles.append(low + 0.25)
            medians.append(np.median(found))
    return np.interp(hard, middles, medians) - 0.3 * np.maximum(0, hard - middles[-1])


def usefulness(hard, zipf, evidence, tier):
    """What to learn first: the words met most often, those that few dictionaries list a little later. Among words too rare to count, those that more people know."""
    doubt = np.array([0.5, 0.3, 0.0, 0.0])[evidence]
    return np.where(zipf > 0.1, zipf - doubt, 0.9 - 0.3 * hard - 0.2 * tier)


def read_norms(path):
    """{word: share of people who know it} from the published spreadsheet."""
    import openpyxl

    sheet = openpyxl.load_workbook(path, read_only=True)["Prevalence"]
    rows = sheet.iter_rows(values_only=True)
    names = next(rows)
    w, p, n = names.index("Word"), names.index("Pknown"), names.index("Nobs")
    return {str(r[w]).strip(): (float(r[p]), float(r[n])) for r in rows if r[w] and r[p] is not None}


def read_judged(path):
    with open(path, encoding="utf-8") as f:
        return {w: float(p) for w, p in (line.split("\t") for line in f if not line.startswith("#"))}


def fit(model, norms, judged, path, seed=1):
    """Fits the weights on nine tenths of the normed words, reports the error on the rest, and saves the weights."""
    words = sorted(w for w in norms if w in model.head_of and re.fullmatch(r"[A-Za-z'-]+", w))
    x = np.array([model.features(w) for w in words])
    share = np.array([(norms[w][0] * norms[w][1] + 0.5) / (norms[w][1] + 1) for w in words])
    share = share / 100 if share.max() > 1.5 else share
    y = np.log(share / (1 - share))
    rng = np.random.default_rng(seed)
    test = rng.random(len(words)) < 0.1
    # words that everyone knows are plentiful and carry little information, so the rare ones count for more
    weight = np.where(share > 0.98, 0.35, 1.0)
    a = x[~test] * weight[~test][:, None]
    ridge = 1.0 * np.eye(x.shape[1])
    ridge[0, 0] = 0
    w = np.linalg.solve(a.T @ x[~test] + ridge, a.T @ y[~test])
    guess = x[test] @ w
    known = 1 / (1 + np.exp(-guess))
    report = {
        "words": len(words),
        "correlation": round(float(np.corrcoef(guess, y[test])[0, 1]), 3),
        "median error in share known": round(float(np.median(np.abs(known - share[test]))), 3),
        "mean share, predicted and true": [round(float(known.mean()), 3), round(float(share[test].mean()), 3)],
    }
    rare_words = sorted(x for x in judged if x in model.head_of)
    r = np.array([model.features(x) for x in rare_words])
    goal = np.array([math.log(judged[x] / (1 - judged[x])) for x in rare_words])
    f = model.rare_features(r, r @ w)
    fold = np.arange(len(rare_words)) % 5
    left_out = np.empty(len(rare_words))
    for k in range(5):
        a, b = f[fold != k], goal[fold != k]
        left_out[fold == k] = f[fold == k] @ np.linalg.solve(a.T @ a + 2.0 * np.eye(f.shape[1]), a.T @ b)
    rare = np.linalg.solve(f.T @ f + 2.0 * np.eye(f.shape[1]), f.T @ goal)
    report["rare words judged"] = len(rare_words)
    report["rare words, correlation (five folds)"] = round(float(np.corrcoef(left_out, goal)[0, 1]), 3)
    report["rare words, mean share, predicted and judged"] = [round(float((1 / (1 + np.exp(-left_out))).mean()), 3), round(float(np.mean([judged[x] for x in rare_words])), 3)]
    out = {"about": "Weights of data/lexicon/difficulty.py, fitted once; see docs/data-sources.md.", "report": report,
           "weights": [round(float(v), 5) for v in w], "rare": [round(float(v), 5) for v in rare]}
    hard = model.predict(words, out)
    out["natives"] = {age: [round(ability_for(n / LIST, hard), 2) for n in known] for age, known in NATIVES.items()}
    with open(path, "w") as f:
        json.dump(out, f, indent=1)
        f.write("\n")
    return report, words, x @ w, y
