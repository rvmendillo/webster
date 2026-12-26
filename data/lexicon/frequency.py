"""How often people use a word itself.

The frequency list counts spellings in small letters. It adds the town to "york", every "comes" of "come" to the musical
term "comes", and says nothing about "Christmas". Here a word keeps only the uses that are its own: names are told apart by
the capital letters in books, inflected forms by how often the editors of WordNet met the word itself in tagged text.
"""
import math

from .headwords import GRAMMAR, base_of, only_a_form

ENOUGH = 30  # uses in the books that say something about capital letters
OLD_ONLY = 0.05  # a word with fewer uses than this share of what its frequency promises is newer than the books
TAGGED_TEXT = 700_000  # words of running text behind WordNet's counts
RARE = 1.5
# The list was made from the web, subtitles and Wikipedia, which are full of abbreviations, foreign words and names. A short word
# that few dictionaries have is much rarer than its spelling: "al", "na", "gif". The most such a word can reach, by its number of
# letters (up to three, four, more), for words that no list of 12Dicts has, a long list has, a short list has, or a learner's list has.
CEILING = [(1.5, 2.0, 3.0), (2.5, 3.2, 9), (3.0, 9, 9), (9, 9, 9)]
CEILING_OF_CAPITALS = [2.0, 3.0, 9, 9]


def zipf(count, total):
    return 9 + math.log10(count / total)


class Frequency:
    def __init__(self, pool, letters, tagged):
        """letters: {word: (uses with a small letter, uses with a capital)}, with the size of the books under "".
        tagged: {word: how often it was met in tagged text}, for words that WordNet has."""
        self.pool, self.letters, self.tagged = pool, letters, tagged
        self.size = sum(letters[""])

    def spelling(self, s):
        """The frequency of a spelling with exactly these small and capital letters (Zipf scale), or 0 when it is not known."""
        low = s.lower()
        z = self.pool.zipf.get(low, 0.0)
        if not z:
            return 0.0
        small, capital = self.letters.get(low, (0, 0))
        n, mine = small + capital, small if s == low else capital
        listed = s in self.pool.listed
        if n >= ENOUGH and (not listed or n >= OLD_ONLY * self.size * 10 ** (z - 9)):
            share = (mine + 0.5) / (n + 1)
        elif s != low:
            share = 0.9
        elif s.capitalize() not in self.pool.names or self.evidence(s) >= 2:
            share = 1.0
        else:
            share = 0.05 if listed else 0.005  # a name of today: "kylie", also a boomerang
        return max(0.01, z + math.log10(share))

    def evidence(self, w):
        """How many dictionaries have a word: 3 when nearly all do, or when it is known to be new; 0 when none of the lists has it."""
        lists = self.pool.twelve
        if any(w in lists[x] for x in ("6of12", "3esl", "neol2016")):
            return 3
        return 2 if w in lists["2of12"] else 1 if w in self.pool.listed else 0

    def ceiling(self, w):
        return CEILING[self.evidence(w)][min(5, max(3, len(w))) - 3] if w.islower() else CEILING_OF_CAPITALS[self.evidence(w)]

    def word(self, w):
        """The frequency of a word without the uses of a name or of another word that is spelled like it."""
        z = self.spelling(w)
        if not z or w in GRAMMAR:
            return z
        if only_a_form(self.pool, w):
            z = min(z - 2, RARE)
        elif base_of(self.pool, w) is not None:
            met = self.tagged.get(w, 0)
            z = min(z if met else z - 0.7, max(zipf(met + 0.5, TAGGED_TEXT), z - 2))
        return max(0.01, min(z, self.ceiling(w)))

    def together(self, w, spellings):
        """The frequency of a word in all its spellings and inflected forms. What a name takes from the word, it takes from its forms too."""
        z = self.pool.zipf
        lost = self.spelling(w) - z.get(w.lower(), 0.0)
        found = [self.word(w)] + [min(self.spelling(s), z.get(s.lower(), 0.0) + lost) for s in spellings if s != w]
        total = sum(10 ** x for x in found if x > 0)
        return min(self.ceiling(w) + 0.2, max(0.0, math.log10(total))) if total else 0.0
