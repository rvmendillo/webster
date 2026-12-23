"""Open English WordNet 2025 (WN-LMF XML): lemmas, senses, sentences and relations between senses."""
import gzip
import re
import xml.etree.ElementTree as ET

POS = {"n": "noun", "v": "verb", "a": "adjective", "s": "adjective", "r": "adverb"}
GLOSS_NOTE = re.compile(r"^\((?:usually |often |sometimes )?(?:followed by|used)\b[^)]*\)\s*")


def parse(path):
    """Returns (entries, synsets).

    entries: list of {lemma, pos, forms, ipa, senses: [{id, synset, relations: [(type, sense id)]}]}
    synsets: {id: {pos, gloss, examples, field, members, relations: [(type, synset id)]}}
    """
    entries, synsets = [], {}
    with gzip.open(path) as f:
        for _, el in ET.iterparse(f, events=("end",)):
            if el.tag == "LexicalEntry":
                lemma = el.find("Lemma")
                ipa = {p.get("variety") or "": p.text for p in lemma.findall("Pronunciation") if p.text}
                entries.append({
                    "lemma": lemma.get("writtenForm"),
                    "pos": POS[lemma.get("partOfSpeech")],
                    "forms": [x.get("writtenForm") for x in el.findall("Form")],
                    "ipa": ipa,
                    "senses": [{
                        "id": s.get("id"),
                        "synset": s.get("synset"),
                        "relations": [(r.get("relType"), r.get("target")) for r in s.findall("SenseRelation")],
                    } for s in el.findall("Sense")],
                })
                el.clear()
            elif el.tag == "Synset":
                gloss = " ".join((el.findtext("Definition") or "").split())
                synsets[el.get("id")] = {
                    "pos": POS[el.get("partOfSpeech")],
                    "gloss": gloss,
                    "examples": [" ".join(x.text.split()) for x in el.findall("Example") if x.text],
                    "field": el.get("lexfile"),
                    "members": el.get("members", "").split(),
                    "relations": [(r.get("relType"), r.get("target")) for r in el.findall("SynsetRelation")],
                }
                el.clear()
    return entries, synsets
