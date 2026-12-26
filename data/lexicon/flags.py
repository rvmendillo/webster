"""Finds offensive words, so that the app can keep them out of tests, and old sentences that use them."""
import re

from .books import WORD

HARSH = {"slur", "offensive", "vulgar"}
# Words that old books often use with contempt. A sentence with one of them is only used for the word itself.
OLD_CONTEMPT = set("""negro negroes negress squaw squaws savage savages coolie coolies darky darkies mulatto mulattoes jew jews jewess jewish gypsy gypsies
heathen heathens slave slaves half-breed half-breeds redskin redskins cripple cripples idiot idiots imbecile imbeciles lunatic lunatics whore whores harlot
harlots prostitute rape raped rapes suicide hanged lynch lynched nigger niggers chinaman chinamen jap japs oriental orientals papist papists""".split())

# Definitions of another age: "a name for a negro".
OLD_VIEW = re.compile(r"\b(?:negro(?:es)?|negress|squaws?|half-breeds?|darky|redskins?|savages|mulatto(?:es|s)?|yellow race)\b", re.I)

# WordNet's own warning: "Obscene terms for penis".
OBSCENE = re.compile(r"^obscene terms? for\b", re.I)

# A swear word in a definition stays one, though the word it explains is milder: "Arse" for "aris", "Fucking" for "freaking".
SWEARING = re.compile(r"\b(?:(?:mother|bull)?(?:fuck\w*|shit(?:s|ty|ting|loads?)?)|arse(?:s|d|holes?)?|cunts?|niggers?)\b", re.I)

# Words with an innocent first meaning that most people know for the other one.
ALWAYS = set("fuck faggot chink bitch cock ass retard dyke cum kraut wank dildo bugger spic gook wog dago slut coon tranny twat paki".split())


def offensive(w, senses, entries):
    """True when the meaning a test would use is vulgar, a slur or explained with one, or when that is what the word mostly means."""
    if senses and (set(senses[0]["tags"]) & HARSH or OLD_VIEW.search(senses[0]["gloss"]) or OBSCENE.search(senses[0]["gloss"]) or SWEARING.search(senses[0]["gloss"])):
        return True
    for e in entries:
        live = [s for s in e["s"] if not {"obsolete", "archaic"} & set(s["t"])]
        if live and ({"slur", "ethnic-slur"} & set(live[0]["t"]) or all((HARSH | {"derogatory"}) & set(s["t"]) for s in live) and any(HARSH & set(s["t"]) for s in live)):
            return True
        break
    return w in ALWAYS


def decent(text, harsh_forms, own):
    """True when a sentence has no offensive word, apart from the word it is an example of."""
    for t in WORD.findall(text):
        t = t.lower()
        if t != own and (t in harsh_forms or t in OLD_CONTEMPT):
            return False
    return True
