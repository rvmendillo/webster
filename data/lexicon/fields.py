"""Puts each word in one of 18 subjects, for the field tests and the map of what a learner knows."""
import collections

import numpy as np

FIELDS = ["Animals", "Plants", "Food and drink", "Body and health", "People", "Mind and feelings", "Language and books",
          "Arts, music and sport", "Faith and myth", "Law and government", "Money and work", "War, ships and travel",
          "Science and maths", "Chemistry and materials", "Earth and sky", "Things and tools", "Qualities", "Actions and events"]
AN, PL, FO, BO, PE, MI, LA, AR, FA, LAW, MO, WA, SC, CH, EA, TH, QU, AC = range(18)

LEXFILE = {
    "noun.animal": AN, "noun.plant": PL, "noun.food": FO, "noun.body": BO, "noun.person": PE, "noun.cognition": MI, "noun.feeling": MI,
    "noun.motive": MI, "noun.communication": LA, "noun.group": PE, "noun.possession": MO, "noun.substance": CH, "noun.object": EA,
    "noun.location": EA, "noun.phenomenon": SC, "noun.quantity": SC, "noun.shape": SC, "noun.time": SC, "noun.relation": SC, "noun.artifact": TH,
    "noun.process": SC, "verb.weather": EA, "verb.consumption": FO, "verb.emotion": MI, "verb.cognition": MI, "verb.communication": LA,
    "verb.possession": MO, "verb.body": BO, "verb.competition": AR,
}
TOPIC = {
    AN: "zoology entomology ornithology ichthyology herpetology malacology zootomy horses pets animal mammal flora-fauna falconry animal-husbandry zoological-science",
    PL: "botany mycology horticulture phytopathology flora",
    FO: "food cooking cookery beverages brewing gastronomy culinary wine",
    BO: "medicine anatomy pathology physiology surgery dentistry pharmacology neurology immunology psychiatry medical-specialty body-waste OB gestation ophthalmology obstetrics oncology veterinary",
    MI: "psychology philosophy emotions psychological-science metaphysics epistemology ethics",
    LA: "linguistics grammar phonology phonetics literature poetry prosody writing publishing journalism typography printing rhetoric poesy translation-studies narratology semantics lexicography",
    AR: "music arts art theater dancing ballet film television photography sports ball-games games card-games board-games chess cricket golf baseball tennis fencing wrestling "
        "martial-arts hobbies ball football American-football softball athletics drama dramatic-art performing-arts beaux-arts dance climbing skiing rugby basketball sculpture painting equestrianism",
    FA: "religion Christianity Judaism Islam Hinduism Buddhism Catholicism Roman-Catholicism ecclesiastical theology mythology mysticism biblical astrology occult faith Church-of-Rome "
        "Christian-religion church divinity Hindooism classical-mythology Greek-mythology folklore paganism Sikhism Jainism gnosticism",
    LAW: "law politics government jurisprudence crime administration monarchy nobility heraldry law-enforcement feudalism contract",
    MO: "business finance economics commerce accounting banking insurance numismatics marketing property economic-science taxation real-estate revenue-enhancement",
    WA: "nautical military war transport aviation aeronautics aerospace vehicles automotive railways rail-transport weaponry firearms armed-forces navigation ship boat aircraft aeroplane archery",
    SC: "mathematics physics computing logic statistics geometry algebra optics electricity electronics programming natural-philosophy math computer-science analysis arithmetic "
        "electromagnetism topology set-theory microbiology genetics biology cytology ecology biological-science genetic-science paleontology taxonomy embryology information-technology networking",
    CH: "chemistry organic-chemistry inorganic-chemistry biochemistry metallurgy chemical-science mineralogy crystallography materials",
    EA: "geology geography astronomy meteorology climatology petrology oceanography hydrology cartography geomorphology",
    TH: "architecture engineering carpentry tools textiles fashion construction mechanical-engineering electrical-engineering mining manufacturing furniture clothing crafts tailoring masonry knitting sewing",
}
TOPIC_FIELD = {t: f for f, names in TOPIC.items() for t in names.split()}


class Fields:
    def __init__(self, pool, senses, vectors):
        self.senses, self.vectors = senses, vectors
        name = {}
        for es in pool.oewn.values():
            for e in es:
                for s in e["senses"]:
                    name.setdefault(s["synset"], e["lemma"].replace(" ", "-"))
        self.topics_of = {k: [name.get(t, "") for r, t in v["relations"] if r == "domain_topic"] for k, v in pool.synsets.items()}

    def given(self, w):
        """The subject the dictionaries themselves say, or None."""
        senses = self.senses.all[w]
        if not senses:
            return None
        s = senses[0]
        votes = collections.Counter(TOPIC_FIELD[t] for t in list(s["topics"]) + self.topics_of.get(s["synset"], []) if t in TOPIC_FIELD)
        if votes:
            return votes.most_common(1)[0][0]
        return LEXFILE.get(s["field"])

    def assign(self, words):
        """{word: subject}. Words without a label get the subject whose words have the most similar definitions."""
        given = {w: self.given(w) for w in words}
        gloss = {w: self.senses.all[w][0]["gloss"] for w in words if self.senses.all[w]}
        known = sorted(w for w in words if given[w] is not None and w in gloss)
        x = self.vectors.of([gloss[w] for w in known])
        y = np.array([given[w] for w in known])
        # one ridge regression per subject, on the vectors of the labelled words, each subject weighted alike
        n = len(FIELDS)
        size = np.maximum(np.bincount(y, minlength=n), 1)
        weight = (len(y) / size[y]) ** 0.5
        goal = np.zeros((len(y), n), dtype=np.float32)
        goal[np.arange(len(y)), y] = 1
        a = x * weight[:, None]
        w_matrix = np.linalg.solve(a.T @ x + 5 * np.eye(x.shape[1]), a.T @ goal)
        out = {w: f for w, f in given.items() if f is not None}
        rest = sorted(w for w in words if w not in out and w in gloss)
        score = self.vectors.of([gloss[w] for w in rest]) @ w_matrix
        order = np.sort(score, axis=1)
        for i, w in enumerate(rest):
            pos = self.senses.all[w][0]["pos"]
            sure = order[i, -1] > 0.33 and order[i, -1] - order[i, -2] > 0.12
            if pos in ("adjective", "adverb") and not sure:
                out[w] = QU
            elif pos == "verb" and not sure:
                out[w] = AC
            else:
                best = int(score[i].argmax())
                out[w] = best if sure or pos not in ("adjective", "adverb", "verb") else QU
        for w in words:
            if w not in out:
                out[w] = AC
        return out
