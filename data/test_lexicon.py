#!/usr/bin/env python3
# /// script
# requires-python = ">=3.12"
# dependencies = ["numpy==2.5.5", "msgpack==1.2.4", "orjson==3.13.0"]
# ///
"""Tests of the code that builds the word database, on small made-up inputs. The finished database has its own checks (verify.py).

    uv run data/test_lexicon.py
"""
import gzip
import json
import os
import re
import sqlite3
import sys
import tempfile
import types
import unittest
import zipfile

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)

import msgpack  # noqa: E402
import numpy as np  # noqa: E402

import verify  # noqa: E402
from lexicon import (books, difficulty, families, flags, frequency, gaps, graded, headwords, inflect, lists, oewn, options, passages,  # noqa: E402
                     pseudowords, roots, sentences, senses, webster1913, wiktionary, writer)


class Bag:
    """Stands in for the vectors of a language model: two texts are alike when they share words."""

    def __init__(self):
        self.row, self.seen = self, {}

    def __contains__(self, text):
        return True

    def of(self, texts):
        out = np.zeros((len(texts), 400), dtype=np.float32)
        for i, t in enumerate(texts):
            for w in set(re.findall(r"[a-z]+", t.lower())) - {"a", "an", "the", "of", "to", "or", "in", "and", "not"}:
                out[i, self.seen.setdefault(w, len(self.seen))] = 1
        return out / np.maximum(np.linalg.norm(out, axis=1, keepdims=True), 1e-9)

    def alike(self, a, b):
        return float(self.of([a])[0] @ self.of([b])[0])


def sense(gloss, pos="noun", **more):
    return {"pos": pos, "gloss": gloss, "src": "oewn", "synset": None, "field": None, "tags": [], "links": set(), "ants": set(), "syns": set(),
            "examples": [], "topics": [], "count": 0, "cluster": 0, **more}


def meanings(table):
    """An object with what families and options read from Senses. table: {word: [senses]}"""
    s = types.SimpleNamespace(all=table, hints={w: [] for w in table})
    s.main_glosses = lambda w: [table[w][0]["gloss"]]
    s.main_links = lambda w: table[w][0]["links"]
    s.same_as = lambda w: None
    return s


class Forms(unittest.TestCase):
    def test_regular_verbs(self):
        for w, past, ing, present in [("hope", "hoped", "hoping", "hopes"), ("stop", "stopped", "stopping", "stops"), ("carry", "carried", "carrying", "carries"),
                                      ("die", "died", "dying", "dies"), ("fix", "fixed", "fixing", "fixes"), ("play", "played", "playing", "plays"),
                                      ("agree", "agreed", "agreeing", "agrees"), ("open", "opened", "opening", "opens"), ("strip", "stripped", "stripping", "strips"), ("dye", "dyed", "dyeing", "dyes")]:
            f = inflect.regular(w, "verb")
            self.assertEqual((f["past"], f["ing"], f["present"]), (past, ing, present), w)

    def test_plurals(self):
        for w, p in [("cat", "cats"), ("box", "boxes"), ("lady", "ladies"), ("day", "days"), ("church", "churches")]:
            self.assertEqual(inflect.regular(w, "noun"), {"plural": p})
        self.assertEqual(inflect.regular("happy", "adjective"), {})

    def test_kinds_from_wiktionary_tags(self):
        for tags, kind in [({"plural"}, {"plural"}), ({"past", "participle"}, {"participle"}), ({"past"}, {"past"}), ({"gerund"}, {"ing"}),
                           ({"present", "participle"}, {"ing"}), ({"third-person", "singular", "present"}, {"present"}), ({"comparative"}, {"comparative"}),
                           ({"superlative"}, {"superlative"}), ({"plural", "past"}, {"past"}), ({"plural", "present"}, set()), ({"third-person", "plural"}, set())]:
            self.assertEqual(headwords.form_kinds(tags), kind, tags)

    def test_the_form_of_a_gap(self):
        forms = {"past": ["went"], "participle": ["gone"], "present": ["goes"]}
        text = "She went home."
        self.assertEqual(gaps.form_of_gap(text, 4, 4, "go", forms), "past")
        self.assertIsNone(gaps.form_of_gap("They go home.", 5, 2, "go", forms))
        self.assertEqual(gaps.form_of_gap("They wend home.", 5, 4, "go", forms), "variant")


class Words(unittest.TestCase):
    def pool(self, **more):
        lexicon = [
            {"w": "abate", "p": "verb", "s": [{"g": "To lessen.", "t": []}], "f": [["abates", ["present", "singular", "third-person"]], ["abated", ["past"]], ["abated", ["participle", "past"]]]},
            {"w": "abates", "p": "verb", "l": [["form_of", "abate", ["form-of", "present", "singular", "third-person"]]]},
            {"w": "colour", "p": "noun", "s": [{"g": "British spelling of color", "t": ["alt-of"]}]},
            {"w": "color", "p": "noun", "s": [{"g": "The hue of a thing.", "t": []}]},
            {"w": "zorp", "p": "noun", "s": [{"g": "A made-up command.", "t": []}]},
            {"w": "wordle", "p": "noun", "s": [{"g": "A game of words.", "t": []}]},
            {"w": "Boston", "p": "name"},
            {"w": "Buddhist", "p": "adjective", "s": [{"g": "Of or relating to Buddhism.", "t": []}]},
        ]
        empty = {k: set() for k in ("2of12", "6of12", "3esl", "3of6all", "5d+2a", "neol2016")}
        old = [{"heads": ["whilom"], "pos": "adverb", "etym": None, "senses": [{"text": "Formerly; once.", "labels": ["Obs"], "field": None, "quotes": []}], "syn": None, "runons": []}]
        args = dict(oewn_entries=[], synsets={}, enable={"abate", "abates", "abated", "color", "colour"}, twelve=dict(empty, **{"6of12": {"color", "abate", "Buddhist"}}),
                    yawl={"abate"}, zipf={"abate": 2.4, "wordle": 3.6, "zorp": 0.0, "color": 5}, wikt_entries=lexicon, w1913=old)
        return headwords.Pool(**{**args, **more})

    def test_sets(self):
        p = self.pool()
        p.spelt.add("whilom")
        chosen, dropped = headwords.candidates(p)
        self.assertEqual(chosen["abate"], headwords.CORE)
        self.assertEqual(chosen["Buddhist"], headwords.CORE)
        self.assertEqual(chosen["wordle"], headwords.MORE)
        self.assertEqual(chosen["whilom"], headwords.OLD)
        self.assertEqual(dropped["abates"], "no meaning")
        p.wikt["abated"].append({"w": "abated", "p": "verb", "s": [{"g": "Lessened.", "t": []}]})
        self.assertEqual(headwords.reason_to_drop(p, "abated", headwords.CORE), "inflected form")
        self.assertNotIn("zorp", chosen, "nobody uses it")
        self.assertNotIn("Boston", chosen, "a name")

    def test_a_word_that_is_listed_only_as_a_form(self):
        p = self.pool()
        entry = lambda w, *tags: {"w": w, "p": "noun", "s": [{"g": "A thing apart.", "t": list(tags)}]}
        p.zipf.update({"button": 4.0, "buttons": 4.0, "ate": 4.3, "eat": 5.0, "looks": 5.0, "look": 5.7, "pants": 4.3, "pant": 3.0, "could": 6.0, "can": 6.2, "wold": 3.0, "will": 6})
        for form, base in [("buttons", "button"), ("ate", "eat"), ("looks", "look"), ("pants", "pant"), ("could", "can"), ("wold", "will")]:
            p.inflected[form] = {base: {"plural"}}
            p.wikt[form] = [entry(form, *(["archaic"] if form == "wold" else []))]
        p.separate |= {"ate", "looks", "could"}
        self.assertEqual([w for w in ("buttons", "ate", "looks", "pants", "could", "wold", "color") if headwords.only_a_form(p, w)], ["buttons", "ate", "wold"])
        p.enable |= {"buttons", "ate", "looks", "pants", "wold"}
        p.old["buttons"] = p.old["wold"] = [{"heads": ["x"], "pos": "noun", "senses": [{"text": "A thing apart.", "labels": [], "field": None, "quotes": []}]}]
        p.separate.add("pants")
        p.spelt.add("wold")
        chosen, _ = headwords.candidates(p)
        self.assertEqual([chosen.get(w) for w in ("buttons", "ate", "looks", "pants", "wold")], [headwords.MORE, headwords.MORE, headwords.CORE, headwords.CORE, headwords.OLD])

    def test_a_name_in_small_letters_is_not_a_word(self):
        p = self.pool()
        old = lambda text: [{"heads": ["x"], "pos": "noun", "senses": [{"text": text, "labels": [], "field": None, "quotes": []}]}]
        p.old["boston"], p.old["buddhist"], p.old["lodge"] = old("A town."), old("One who follows Buddha."), old("A small house.")
        self.assertEqual([headwords.only_a_name(p, w) for w in ("boston", "buddhist", "lodge", "Buddhist")], [True, True, False, False])
        self.assertEqual(headwords.reason_to_drop(p, "buddhist", headwords.MORE), "written with a capital")

    def test_choosing_words_twice_gives_the_same(self):
        p = self.pool()
        p.old["aaronic"] = [{"heads": ["aaronic"], "pos": "adjective", "senses": [{"text": "Pertaining to Aaron, the first high priest.", "labels": [], "field": None, "quotes": []}]}]
        p.spelt.add("Aaronic")
        p.wikt["Aaronic"].append({"w": "Aaronic", "p": "adjective", "s": [{"g": "Of or relating to Aaron.", "t": []}]})
        first = headwords.candidates(p)
        self.assertEqual(first[0].get("Aaronic"), headwords.OLD)
        self.assertIn("Aaronic", p.old, "it has its entry of 1913 after the first time")
        self.assertEqual(headwords.candidates(p), first)

    def test_entries_that_only_point_to_another_word(self):
        for text in ("Imp. & p. p. of Lend.", ", pl. of Phalanx.", "Of Know", "See Rostrum, 2", "Imp. & archaic p. p. of Write.", ", the 2d pers. sing. imp. of Do.", "Same as Slav", "A form of the pat tense of Bid",
                     "The past or preterit tense of Arise", ", pl of Wife", "The plural of this. See This."):
            self.assertRegex(text, headwords.POINTER)
            self.assertEqual(headwords.OLD_FORM.match(text) is None, text.startswith(("See", "Same", "A form")), text)
        for text in ("Of gold", "Of or pertaining to China; peculiar to China.", "A variety of winter apple of medium size", "The present time", "Pl. The leaves of a plant", "To see Rome", "A past event"):
            self.assertNotRegex(text, headwords.POINTER)

    def test_variants_share_one_entry(self):
        p = self.pool()
        p.enable -= {"abates", "abated"}
        chosen, _ = headwords.candidates(p)
        chosen["colour"] = headwords.CORE
        self.assertEqual(headwords.fold_variants(p, chosen)["colour"], "color")

    def test_what_is_only_another_spelling(self):
        p = self.pool()
        entry = lambda *synsets: [{"lemma": "x", "pos": "noun", "senses": [{"id": s, "synset": s, "relations": []} for s in synsets]}]
        p.oewn.update({"theater": entry("play", "war"), "theatre": entry("play", "war"), "storey": entry("floor"), "story": entry("tale", "floor"), "exam": entry("test"), "examine": entry("look"),
                       "inhumane": entry("cruel"), "inhuman": entry("unlike"), "vice": entry("sin"), "vise": entry("tool")})
        self.assertTrue(headwords.twins(p, "theatre", "theater"))
        self.assertFalse(headwords.twins(p, "storey", "story"), "they share one meaning")
        self.assertFalse(headwords.twins(p, "storey", "none"))
        self.assertTrue(headwords.same_word(p, "storey", "story"))
        self.assertFalse(headwords.same_word(p, "exam", "examine"))
        p.alternative.add(("inhumane", "inhuman"))
        self.assertTrue(headwords.same_word(p, "inhumane", "inhuman"))
        self.assertFalse(headwords.same_word(p, "inhumane", "inhuman", {("inhuman", "inhumane")}), "unless it was decided by hand")
        self.assertTrue(headwords.same_word(p, "hot-dog", "hotdog"))
        p.wikt["chon"] = p.wikt["jun"] = [{"w": "x", "p": "noun", "s": [{"g": "Money.", "t": []}]}]
        self.assertFalse(headwords.same_word(p, "chon", "jun"))
        p.separate |= {"theater", "color", "analyze", "gray"}
        self.assertEqual([headwords.american(p, *x) for x in (("theatre", "theater"), ("color", "colour"), ("analyse", "analyze"), ("grey", "gray"), ("greyhound", "grayhound"), ("vise", "vice"))],
                         ["theater", "color", "analyze", "gray", None, None])
        chosen = {w: headwords.CORE for w in ("theater", "theatre", "storey", "story", "vise", "vice", "exam", "examine")}
        p.variant_of["exam"]["examine"] = 1
        self.assertEqual(headwords.fold_variants(p, chosen), {"theatre": "theater"})
        self.assertEqual(headwords.fold_variants(p, chosen, same={("storey", "story"), ("a", "b")}), {"theatre": "theater", "storey": "story"})

    def test_a_form_of_poetry_is_no_variant(self):
        for gloss in ("Alternative spelling of colour", "UK and Commonwealth standard spelling of color.", "Obsolete form of kestrel.", "A variant of jeep (sense 2)", "American, Canadian, and Philippines standard spelling of aluminium.",
                      "Dated spelling of gaol", "Alternative letter-case form of nadir"):
            self.assertRegex(gloss, headwords.VARIANT_GLOSS)
        for gloss in ("A modern, vigorous form of yoga", "The people who ride a form of transportation.", "Material in the form of fibres.", "A form of poker", "A version of events"):
            self.assertNotRegex(gloss, headwords.VARIANT_GLOSS)

    def test_a_name_is_not_a_word_because_someone_made_a_verb_of_it(self):
        p = self.pool()
        word = lambda pos, gloss: [{"w": "x", "p": pos, "s": [{"g": gloss, "t": []}]}]
        p.names |= {"Barbados", "Peoria", "Cora", "Celsius", "Adriatic", "Huron", "Stockholm"}
        p.wikt.update({"Barbados": word("verb", "To press-gang."), "Peoria": word("noun", "A member of a Native American tribe."), "Cora": word("noun", "A member of the Cora people."),
                       "Celsius": word("adjective", "Relating to a scale."), "Adriatic": word("adjective", "Of or pertaining to the Adriatic Sea."), "Huron": word("noun", "A member of the Wyandot people."),
                       "Mede": word("noun", "An inhabitant of Media."), "Hispanicize": word("verb", "To make Spanish.")})
        p.listed |= {"Barbados", "Hispanicize"}
        p.zipf.update({"barbados": 3.4, "peoria": 3.0, "cora": 2.2, "celsius": 3.3, "adriatic": 2.9, "huron": 3.1})
        p.twelve["6of12"].add("Celsius")
        self.assertEqual([w for w in p.wikt if w[0].isupper() and headwords.is_capital_word(p, w)], ["Buddhist", "Cora", "Celsius", "Adriatic", "Huron", "Mede", "Hispanicize"])

    def test_an_old_meaning_does_not_make_a_word_of_a_form(self):
        p = self.pool()
        entry = lambda w, *tags: [{"w": w, "p": "noun", "s": [{"g": "A thing apart.", "t": list(tags)}]}]
        p.wikt.update({"bays": entry("bays", "obsolete"), "bay": entry("bay"), "it's": entry("it's", "dialectal"), "madding": entry("madding", "archaic"), "reins": entry("reins")})
        p.inflected.update({"bays": {"bay": {"plural"}}, "madding": {"mad": {"ing"}}, "reins": {"rein": {"plural"}}})
        p.zipf.update({"bay": 4.5, "bays": 3.3, "mad": 5, "madding": 2, "rein": 3.4, "reins": 3.3})
        self.assertEqual([w for w in ("bays", "it's", "madding", "reins", "bay", "none") if headwords.an_old_form(p, w)], ["bays", "it's"])
        self.assertEqual(headwords.reason_to_drop(p, "bays", headwords.CORE), "inflected form")
        p.old["bays"] = [{"heads": ["bays"], "pos": "noun", "senses": [{"text": "See Baize, a cloth.", "labels": [], "field": None, "quotes": []}, {"text": "A kind of cloth.", "labels": [], "field": None, "quotes": []}]}]
        p.enable |= {"bays"}
        p.spelt.add("bays")
        self.assertEqual(headwords.candidates(p)[0]["bays"], headwords.OLD)

    def test_sources_of_a_word(self):
        self.assertEqual(headwords.source_bits(self.pool(), ["whilom"]), headwords.BIT["webster1913"])
        self.assertEqual(headwords.source_bits(self.pool(), ["abate"]), sum(headwords.BIT[s] for s in ("enable", "12dicts", "yawl", "wiktionary")))

    def test_inflection_table(self):
        p = self.pool()
        s = meanings({"abate": [sense("to lessen", "verb")], "color": [sense("hue")]})
        t = inflect.table(p, s, {"abate": ["abate"], "color": ["color", "colour"]})
        self.assertEqual(t["abate"], {"present": ["abates"], "past": ["abated"], "participle": ["abated"]})
        self.assertEqual(t["color"], {"variant": ["colour"]})


class Family(unittest.TestCase):
    def test_spelling_links(self):
        for word, base, affix in [("happiness", "happy", "ness"), ("unhappy", "happy", "un"), ("stopped", "stop", "ed"), ("obdurately", "obdurate", "ly"),
                                  ("creation", "create", "ion"), ("nonstop", "stop", "non")]:
            self.assertEqual((families.spelling_link(word, base) or [None])[0], affix, word)
        self.assertIsNone(families.spelling_link("waterfall", "water"))

    def build(self, table, zipf, apart=(), inflected=None):
        pool = types.SimpleNamespace(zipf=zipf, wikt={}, inflected=inflected or {})
        heads = {w: 0 for w in table}
        f = families.Families(heads, pool, meanings(table), {}, Bag(), set(apart)).build([])
        return f, f.heads_of_families(heads)

    def test_a_family_needs_a_shared_meaning(self):
        table = {"obdurate": [sense("stubborn and unmoved", "adjective")], "obdurately": [sense("in an obdurate, stubborn and unmoved way", "adverb")],
                 "sew": [sense("join with thread", "verb")], "sewer": [sense("a drain for waste water")]}
        _, head = self.build(table, {"obdurate": 2, "sew": 3.5, "sewer": 3.4})
        self.assertEqual(head["obdurately"], "obdurate")
        self.assertEqual(head["sewer"], "sewer")

    def test_pairs_kept_apart(self):
        table = {"slip": [sense("slide by accident", "verb")], "slipper": [sense("a light shoe easy to slip on, slide and slip off")]}
        zipf = {"slip": 4, "slipper": 3}
        self.assertEqual(self.build(table, zipf)[1]["slipper"], "slip")
        self.assertEqual(self.build(table, zipf, {("slipper", "slip")})[1]["slipper"], "slipper")

    def test_a_word_that_is_only_a_base_and_grammar(self):
        table = {"tetanus": [sense("a serious infection of the nerves")], "tetanal": [sense("Of or relating to tetanus", "adjective")], "shear": [sense("cut the wool off", "verb")], "sheep": [sense("a woolly animal")],
                 "sheepshearer": [sense("One who shears sheep")], "shipmate": [sense("an old sailor on the same ship")], "ship": [sense("a large boat")], "tickle": [sense("touch lightly", "verb")],
                 "tickling": [sense("the act of tickling")]}
        f, heads = self.build(table, {"tetanus": 3, "shear": 3, "sheep": 4.4, "ship": 5, "tickle": 3}, inflected={"shears": {"shear": {"present"}}, "tickling": {"tickle": {"ing"}}})
        self.assertEqual({w: heads[w] for w in ("tetanal", "sheepshearer", "shipmate", "tickling")}, {"tetanal": "tetanus", "sheepshearer": "shear", "shipmate": "shipmate", "tickling": "tickle"})
        self.assertEqual(f.why["tetanal"][2], "made of it")

    def test_one_more_word_does_not_make_a_meaning(self):
        table = {"podzol": [sense("an infertile acid soil")], "podzolize": [sense("To transform into podzol.", "verb")], "lyophobe": [sense("A lyophobic substance.")],
                 "lyophobic": [sense("that has little liking for its solvent", "adjective")], "species": [sense("a kind of living thing")], "specie": [sense("coins, not paper")],
                 "speciocide": [sense("The destruction of a species.")], "ogre": [sense("a cruel giant that eats people")], "ogrishly": [sense("In an ogrish manner.", "adverb")]}
        f, heads = self.build(table, {"podzol": 1, "lyophobic": 1, "species": 5, "specie": 2, "ogre": 3}, inflected={"species": {"specie": {"plural"}}})
        self.assertEqual({w: heads[w] for w in table}, {"podzol": "podzol", "podzolize": "podzol", "lyophobe": "lyophobe", "lyophobic": "lyophobe", "species": "species", "specie": "specie",
                                                        "speciocide": "species", "ogre": "ogre", "ogrishly": "ogre"})
        self.assertEqual(f.stems("proactiveness"), set())

    def test_unlikely_base_forms_are_ignored(self):
        f, _ = self.build({"do": [sense("perform", "verb")], "doe": [sense("a female deer")]}, {"do": 6.5, "doe": 3}, inflected={"does": {"do": {"present"}, "doe": {"plural"}}})
        self.assertEqual(f.lemmas("does"), ["do"])

    def test_an_adverb_does_not_head_its_adjective(self):
        table = {"sedulous": [sense("diligent and careful", "adjective")], "sedulously": [sense("in a sedulous, diligent and careful way", "adverb")]}
        self.assertEqual(self.build(table, {"sedulously": 1.2})[1]["sedulously"], "sedulous")

    def test_the_list_of_exceptions_is_well_formed(self):
        pairs = families.read_pairs(os.path.join(HERE, "apart.txt"))
        self.assertTrue(all(len(p) == 2 for p in pairs))
        self.assertGreater(len(pairs), 200)
        same = families.read_pairs(os.path.join(HERE, "same.txt"))
        self.assertTrue(all(len(p) == 2 for p in same) and not same & pairs and not {(b, a) for a, b in same} & pairs)
        self.assertGreater(len(senses.read_meanings(os.path.join(HERE, "meanings.tsv"))), 200)


class Choices(unittest.TestCase):
    def test_definitions_that_give_the_word_away(self):
        head, forms = {"waterfall": "waterfall", "obdurate": "obdurate", "obduracy": "obdurate"}, {"waters": "water"}
        self.assertEqual(options.own_piece("a steep fall of the water of a river", "waterfall", head, forms), "fall")
        self.assertEqual(options.own_piece("showing obduracy", "obdurate", head, forms), "obduracy")
        self.assertIsNone(options.own_piece("stubborn in wrongdoing", "obdurate", head, forms))
        head = {w: w for w in ("tea", "pot", "teapot", "party")}
        self.assertEqual(options.own_piece("a pot for tea", "teapot", head, {}), "pot")
        self.assertIsNone(options.own_piece("a gathering where art is shown", "party", head, {}), "a piece is a word of its own")
        for w, gloss, found in [("slumdog", "a person who lives in the slums", ("slums", "slum")), ("self-improvement", "the act of improving yourself", ("improving", "improv")),
                                ("dechristianize", "to turn from Christianity", ("christianity", "christiani")), ("wander", "to have wandered about", ("wandered", "wander"))]:
            self.assertEqual(options.own_pieces(gloss, w, {w: w}, {"slums": "slum"}), [found])
        self.assertEqual(options.own_pieces("to have gone away", "go", {"go": "go"}, {"gone": "go"}), [("gone", "gone")], "a form that looks different")
        self.assertEqual(options.own_pieces("a relation of being apart", "isolation", {}, {}), [], "a shared ending says nothing")

    def test_the_main_meaning_is_the_one_to_test(self):
        table = {"mother": [sense("a woman who is a mother of a child she bore"), sense("a slimy mass of yeast cells", cluster=1)],
                 "arch": [sense("form an arch", "verb"), sense("a curved shape that spans an opening")],
                 "sunlight": [sense("light of the sun"), sense("work at a second job in the daytime", "verb", cluster=1)],
                 "crane": [sense("a crane bird", count=1), sense("a machine that lifts heavy loads", cluster=1, count=9)],
                 "whilom": [sense("a former time", tags=["obsolete"]), sense("once, at some time that has passed", "adverb")]}
        o = options.Options(meanings(table | {"sun": [sense("a star")], "light": [sense("a lamp")]}), {w: w for w in [*table, "sun", "light"]}, {}, Bag(), {}, {}, set())
        self.assertEqual({w: o.sense[w] for w in table}, {"mother": 0, "arch": 1, "sunlight": 1, "crane": 1, "whilom": 1})
        self.assertEqual((o.leak["mother"], o.leak["arch"]), ("mother", None))

    def test_long_definitions_are_cut_at_a_pause(self):
        self.assertEqual(options.cut_length("short"), 5)
        long = "a large grey animal with a trunk and two long tusks; it lives in Africa and in Asia, where it is also kept for work in the forests"
        self.assertEqual(long[:options.cut_length(long)], "a large grey animal with a trunk and two long tusks")
        self.assertLessEqual(options.cut_length("word " * 80), 150)

    def test_wrong_options_are_wrong(self):
        table = {"cat": [sense("a small furry animal kept in a house", syns={"puss"})], "puss": [sense("a small furry animal in a house")],
                 "dog": [sense("a loyal furry animal that barks")], "horse": [sense("a large animal that people ride")],
                 "cow": [sense("a large animal kept for milk")], "kitty": [sense("a gentle animal of the house", syns={"cats"})], "catlike": [sense("a small animal like a cat", "noun")],
                 "slur": [sense("a rude name for an animal")]}
        head = {w: "cat" if w == "catlike" else w for w in table}
        o = options.Options(meanings(table), head, {"cats": "cat"}, Bag(), {w: 0.0 for w in table}, {}, {"slur"})
        o.prepare(table)
        found, how = o.find(["cat"], np.random.default_rng(1))["cat"]
        self.assertEqual(how, options.CLEAN)
        self.assertEqual(set(found), {"dog", "horse", "cow"}, "no synonym in either direction, no relative, no offensive word")

    def test_wrong_options_for_an_opposite(self):
        table = {"hot": [sense("having much heat inside", ants={"cold"})], "cold": [sense("lacking warmth outside")], "warm": [sense("having some heat", syns={"hot"})],
                 "unhot": [sense("not hot inside")], "icy": [sense("lacking warmth like ice")], "spicy": [sense("having much taste")], "bright": [sense("having much light inside")]}
        o = options.Options(meanings(table), {w: w for w in table}, {}, Bag(), {w: 0.0 for w in table}, {}, set())
        o.prepare(table)
        self.assertEqual(set(o.against("hot", ["cold"], np.random.default_rng(1))) & {"cold", "warm", "unhot", "icy"}, set(), "neither a synonym nor another opposite")

    def test_a_giveaway_is_hidden(self):
        table = {"waterfall": [sense("a steep fall of river water")], "stone": [sense("a small piece of rock")], "bookcase": [sense("a steep case for a book")],
                 "sunrise": [sense("the rise of the sun over a river")], "teapot": [sense("a pot for a drink of tea made with water")], "tea": [sense("a drink")], "pot": [sense("a deep pan")]}
        find = lambda t: (o := options.Options(meanings(t), {w: w for w in t}, {}, Bag(), {w: 0.0 for w in t}, {}, set())).prepare(t) or o.find(["waterfall"], np.random.default_rng(1))["waterfall"]
        self.assertEqual((set((masked := find(table))[0]), masked[1]), ({"bookcase", "sunrise", "teapot"}, options.MASKED), "among words that need a mask too")
        shared = {"watermill": [sense("a mill driven by a stream")], "waterfowl": [sense("a bird that swims on lakes")], "watershed": [sense("a ridge between two valleys")]}
        self.assertEqual((set((found := find(table | shared))[0]), found[1]), (set(shared), options.SHARED), "among words with the same piece")

    def test_no_wrong_option_is_the_opposite_of_another_meaning(self):
        table = {"fail": [sense("not pass a school test badly", "verb", ants={"pass"}), sense("not work badly", "verb", ants={"work"})], "pass": [sense("reach the goal", "verb")],
                 "work": [sense("run as it was made to", "verb")], "run": [sense("a machine badly on", "verb")], "err": [sense("make a silly mistake in school", "verb")], "falter": [sense("walk badly home", "verb", ants={"fail"})]}
        o = options.Options(meanings(table), {w: w for w in table}, {}, Bag(), {w: 0.0 for w in table}, {}, set())
        self.assertEqual(o.opposed_by["fail"], {"falter"})
        o.prepare(table)
        table["work"][0]["syns"] = {"run"}
        self.assertEqual(o.against("fail", ["pass"], np.random.default_rng(1)), ["err"], "run is a word for work, falter names fail as its opposite")

    def test_offensive_words(self):
        self.assertTrue(flags.offensive("x", [sense("a rude word", tags=["vulgar"])], []))
        self.assertTrue(flags.offensive("cuffy", [sense("A name for a negro")], []), "a definition of another age")
        self.assertTrue(flags.offensive("poop", [sense("Obscene terms for feces")], []), "a definition that says so itself")
        for word, meaning in [("aris", "Arse"), ("freaking", "Fucking"), ("shedload", "A shitload; a large amount")]:
            self.assertTrue(flags.offensive(word, [sense(meaning)], []), "a definition that swears")
        for word, meaning in [("realgar", "An ore of arsenic"), ("shittimwood", "Wood of the shittah tree"), ("brach", "A bitch hound"), ("armamentary", "An arsenal")]:
            self.assertFalse(flags.offensive(word, [sense(meaning)], []), meaning)
        self.assertFalse(flags.offensive("tool", [sense("an implement"), sense("Obscene terms for penis")], []), "only the meaning a test would use counts")
        self.assertFalse(flags.offensive("table", [sense("a piece of furniture")], [{"p": "noun", "s": [{"g": "", "t": []}]}]))
        self.assertFalse(flags.decent("The savage wind blew.", set(), "wind"))
        self.assertTrue(flags.decent("The savage wind blew.", set(), "savage"))


class Sentences(unittest.TestCase):
    def test_where_the_word_is(self):
        forms = {"obdurately": "obdurately", "went": "go"}
        self.assertEqual(sentences.find_word("She went home.", "go", forms), (4, 4))
        self.assertEqual(sentences.find_word("Go home!", "go", forms), (0, 2))
        self.assertIsNone(sentences.find_word("A gopher ran.", "go", forms))

    def test_clean_sentences(self):
        self.assertEqual(sentences.fix("It ’s  fine , he said ."), "It 's fine, he said.")
        self.assertTrue(sentences.good("The old man was obdurate in his refusal."))
        for bad in ("Too short.", "It was [sic] an error in the old book.", "See https://example.org for all of the rest."):
            self.assertFalse(sentences.good(bad), bad)
        self.assertEqual(sentences.gap("He was obdurate still.", 7, 8), "He was … still.")
        for text, clean in [("To be, or not to be: / […]", "To be, or not to be:"), ("[34] --Whales[1] are plentiful", "Whales are plentiful"), ("a pup […] I was sent", "a pup … I was sent"),
                            ("so\u00adlemn\u2060 oath", "solemn oath")]:
            self.assertEqual(sentences.fix(text), clean)

    def test_old_print_is_left_out(self):
        known = set("the was sent to him as a present by inn of well known".split())
        self.assertFalse(sentences.readable("Wee ſailed from Peru", known))
        self.assertFalse(sentences.readable("the pup was sent to flonk him frobly to the inn", known))
        self.assertTrue(sentences.readable("the Ioseph was sent, flonk to the well-known inn, 9 ft. to him", known), "one strange word may be a name or a joke")
        for old in ("he was sent vnto the inn", "the inne was well known to him", "he was sent bie the inn"):
            self.assertFalse(sentences.readable(old, known | {"unto"}), old)

    def test_other_languages_and_broken_words_are_left_out(self):
        known = set("recherches sur la biologie et des phasms de muliere in manu tutela the kinds of micro organisms which was a two and three year old child".split())
        self.assertFalse(sentences.readable("Recherches sur la biologie et la biologie des phasms", known))
        self.assertTrue(sentences.readable("the kinds of organisms which was", known))
        self.assertFalse(sentences.readable("the kinds of micro- organisms which was", known))
        self.assertTrue(sentences.readable("a two- and three-year old child", known))

    def test_letters_that_scanners_misread(self):
        zipf = {"buried": 4.6, "and": 7.4, "arid": 3.1, "germ": 3.4, "gem": 3.7, "tie": 4.7, "the": 7.7}
        self.assertEqual([sentences.scan_error(w, zipf) for w in ("burled", "arid", "germ", "tie")], [True, True, False, False])

    def test_the_part_of_speech_in_a_sentence(self):
        for text, w, kind, expected in [("He went down the bore of the gun.", "bore", None, "noun"), ("They bore him.", "bore", None, "verb"), ("He was very cross about it.", "cross", None, None),
                                        ("They used to plank the floor.", "plank", None, "verb"), ("a painted door", "painted", "past", "adjective"), ("He planked it.", "planked", "past", "verb"),
                                        ("The hunting of the fox", "hunting", "ing", "noun"), ("He was too cross.", "cross", None, "adjective"), ("It is the plank bridge.", "plank", None, "noun")]:
            used = sentences.usage(text, text.index(w), len(w), kind)
            self.assertTrue(used is None if expected is None else expected in used, (text, used))
        self.assertNotIn("verb", sentences.usage("He went down the bore of the gun.", 17, 4, None))

    def test_names_and_pieces_of_words_are_not_the_word(self):
        for text, w, right in [("They met at a séance.", "ance", False), ("Unlike La Toupe, she was gay.", "toupe", False), ("He asked: Toupe or wig?", "toupe", True),
                               ("Toupe is an old word.", "toupe", True), ("A Buddhist monk came.", "Buddhist", True), ("“Toupe!” he cried.", "toupe", True), ("the toupe fell", "toupe", True)]:
            start = text.lower().index(w.lower())
            self.assertEqual(sentences.stands_alone(text, start, len(w), w), right, text)

    def test_references(self):
        self.assertEqual(sentences.short_reference("1921, Ben Travers, chapter 5, in A Cuckoo in the Nest, Garden City"), "Ben Travers, A Cuckoo in the Nest, 1921")
        self.assertEqual(sentences.short_reference("no year here"), "")

    def test_choice(self):
        s = [sense("a big river of ice"), sense("a slow person")]
        found = sentences.choose(s, 0, [(0, "The river of ice moved past the big hills.", 4, 5, "oewn", "")], [], [(0.0, "7", "The ice was a big cold river that day.", 4, 3)], lambda b: "Book " + b, Bag())
        self.assertEqual([x[0] for x in found], [0, None])
        self.assertEqual(found[1][5], "Book 7")
        verb = [sense("to drill a big hole", "verb"), sense("the inside of a gun", "noun")]
        books_with = lambda text: [(0.0, "7", text, text.index("bore"), 4)]
        for text, doubtful, count in [("He cleaned the bore of his gun with an old rag.", False, 0), ("They bore a big hole with this old drill.", False, 1), ("They bore the noise well for a long while.", True, 0)]:
            self.assertEqual(len(sentences.choose(verb, 0, [], [], books_with(text), str, Bag(), lambda t: doubtful)), count, text)
        kept = sentences.trim(found * 6, 0)
        self.assertLessEqual(len(kept), 7)
        self.assertEqual(kept[0][0], 0)

    def test_capital_letters_in_books(self):
        with tempfile.NamedTemporaryFile(suffix=".gz", delete=False) as f:
            f.write(gzip.compress(json.dumps({"text": "York is a town. He saw York and a turkey, then Turkey; York again."}).encode() + b"\n" + b'{"text": "the York of today"}\n'))
        small, capital = books.letters(f.name, 1)
        self.assertEqual((capital["york"], small["turkey"], capital["turkey"], small["york"]), (2, 1, 1, 0), "the first word of a sentence does not count, nor does the second book")
        os.unlink(f.name)

    def test_reading_books(self):
        with tempfile.TemporaryDirectory() as d:
            catalog, book, out = (os.path.join(d, x) for x in ("c.gz", "b.gz", "o.gz"))
            with gzip.open(catalog, "wt", encoding="utf-8") as f:
                f.write("Text#,Type,Issued,Title,Language,Authors,Subjects,LoCC,Bookshelves\n"
                        '7,Text,2000-01-01,A Tale: Of Things,en,"Smith, John (John Q.), 1820-1890",,PR,\n8,Sound,2000-01-01,Noise,en,"X, Y",,PR,\n')
            names = books.catalog(catalog)
            self.assertEqual(names, {"7": ("A Tale", "John Smith", 1890, "PR")})
            text = "CHAPTER I\n\nThe captain was quite obdurate about the matter, and nobody could move him at all. \"Go,\" said he.\n\nThou art obdurate, and hast no pity for the poor man at thy gate this night."
            with gzip.open(book, "wt", encoding="utf-8") as f:
                f.write(json.dumps({"id": "7", "text": text}) + "\n" + json.dumps({"id": "9", "text": text}) + "\n")
            easy = set("the captain was quite about matter and nobody could move him at all".split())
            self.assertEqual(books.harvest(book, out, {"obdurate": "obdurate"}, easy, names), 1)
            with gzip.open(out, "rt", encoding="utf-8") as f:
                word, items = json.loads(f.readline())
            self.assertEqual(word, "obdurate")
            score, number, sentence, start, length = items[0]
            self.assertEqual((number, sentence[start:start + length]), ("7", "obdurate"))
            self.assertTrue(sentence.startswith("The captain"))
            wanted, _ = sentences.from_books([out], {"obdurate": 1}, 5)
            self.assertEqual(len(wanted["obdurate"]), 1)

    def test_passages(self):
        head = {w: w for w in ("aa", "bb", "cc", "dd", "ee")}
        text = "x" * 30
        found = [{"text": "one" + text * 6, "credit": "A", "gaps": [(w, i * 30, 2, None, 0.0) for i, w in enumerate(("aa", "bb", "cc", "dd"))]},
                 {"text": "two" + text * 6, "credit": "B", "gaps": [(w, i * 30, 2, None, 1.0) for i, w in enumerate(("aa", "bb", "cc", "ee"))]},
                 {"text": "few" + text * 6, "credit": "C", "gaps": [("aa", 0, 2, None, 0.0), ("aa", 40, 2, None, 0.0), ("bb", 80, 2, None, 0.0), ("cc", 85, 2, None, 0.0)]}]
        chosen, used = passages.choose(found, head, 10)
        self.assertEqual(len(chosen), 2, "the third has fewer than four gaps that are apart and of different words")
        self.assertEqual(used["ee"], 1)
        self.assertTrue(all(len(p["gaps"]) >= 4 for p in chosen))


class Parsers(unittest.TestCase):
    def test_webster_1913(self):
        text = ("Front matter\n*** START OF THE BOOK ***\n\nOBDURATE\nOb\"du*rate, a. Etym: [L. obduratus, p. p.]\n\n"
                "1. Hardened in feelings; stubbornly wicked.\nThe very custom of evil makes the heart obdurate. Hooker.\n\n"
                "2. Harsh; rugged. [R.]\n\nSyn.\n -- Hard; firm. -- Ob\"du*rate*ly, adv. -- Ob\"du*rate*ness, n.\n\n"
                "OBDURE; OBDURED\nOb*dure\", a.\n\nDefn: Obdurate; hard. [Obs.]\n\n*** END OF THE BOOK ***\n")
        with tempfile.NamedTemporaryFile("w", suffix=".txt", delete=False, encoding="utf-8") as f:
            f.write(text)
        entries = webster1913.parse(f.name)
        os.unlink(f.name)
        first, second = entries
        self.assertEqual((first["heads"], first["pos"]), (["obdurate"], "adjective"))
        self.assertEqual([s["text"] for s in first["senses"]], ["Hardened in feelings; stubbornly wicked.", "Harsh; rugged."])
        self.assertEqual(first["senses"][0]["quotes"], [("The very custom of evil makes the heart obdurate.", "Hooker.")])
        self.assertEqual({r[0] for r in first["runons"]}, {"obdurately", "obdurateness"})
        self.assertEqual((second["heads"], second["senses"][0]["labels"]), (["obdure", "obdured"], ["Obs"]))
        self.assertEqual(writer.old_entry(entries[:1]), "a. 1. Hardened in feelings; stubbornly wicked. 2. Harsh; rugged.")

    def test_wiktionary(self):
        line = json.dumps({"word": "abate", "pos": "verb", "senses": [
            {"glosses": ["To lessen."], "tags": ["transitive"], "examples": [{"text": "Abate the noise.", "type": "example", "bold_text_offsets": [[0, 5]]}], "synonyms": [{"word": "reduce"}]},
            {"glosses": ["old form of x"], "tags": ["alt-of"], "alt_of": [{"word": "bate"}]}],
            "forms": [{"form": "abated", "tags": ["past"]}], "sounds": [{"ipa": "/əˈbeɪt/"}], "etymology_text": "From Old French abatre, to beat down."}).encode()
        e = wiktionary.slim(line)
        self.assertEqual((e["w"], e["p"], e["i"], e["o"]), ("abate", "verb", "/əˈbeɪt/", "From Old French abatre, to beat down."))
        self.assertEqual(e["s"], [{"g": "To lessen.", "t": ["transitive"], "e": [["Abate the noise.", "example", 0, 0, 5, ""]], "y": ["reduce"]}])
        self.assertEqual(e["l"], [["alt_of", "bate", ["alt-of"]]])
        self.assertIsNone(wiktionary.slim(json.dumps({"word": "two words", "pos": "noun"}).encode()))

    def test_wordnet(self):
        xml = ('<?xml version="1.0"?><LexicalResource><Lexicon><LexicalEntry id="e1"><Lemma writtenForm="abate" partOfSpeech="v"><Pronunciation variety="US">əˈbeɪt</Pronunciation></Lemma>'
               '<Sense id="s1" synset="y1"><SenseRelation relType="antonym" target="s2"/></Sense></LexicalEntry>'
               '<Synset id="y1" partOfSpeech="v" lexfile="verb.change" members="e1"><Definition>become less</Definition><Example>The storm abated</Example>'
               '<SynsetRelation relType="hypernym" target="y2"/></Synset></Lexicon></LexicalResource>')
        with tempfile.NamedTemporaryFile(suffix=".gz", delete=False) as f:
            f.write(gzip.compress(xml.encode()))
        entries, synsets = oewn.parse(f.name)
        os.unlink(f.name)
        self.assertEqual((entries[0]["lemma"], entries[0]["pos"], entries[0]["ipa"]), ("abate", "verb", {"US": "əˈbeɪt"}))
        self.assertEqual(entries[0]["senses"], [{"id": "s1", "synset": "y1", "relations": [("antonym", "s2")]}])
        self.assertEqual((synsets["y1"]["gloss"], synsets["y1"]["examples"], synsets["y1"]["field"]), ("become less", ["The storm abated"], "verb.change"))

    def test_word_lists(self):
        with tempfile.TemporaryDirectory() as d:
            path = os.path.join(d, "w.whl")
            with zipfile.ZipFile(path, "w") as z:
                z.writestr("wordfreq/data/large_en.msgpack.gz", gzip.compress(msgpack.packb([{"format": "cB"}] + [[] for _ in range(300)] + [["the"], ["cat", "dog"]])))
            self.assertEqual(lists.wordfreq(path), {"the": 6.0, "cat": 5.99, "dog": 5.99})
            path = os.path.join(d, "12.zip")
            with zipfile.ZipFile(path, "w") as z:
                for n in ("American/6of12", "American/2of12", "American/2of12inf", "American/3esl", "International/3of6all", "International/3of6game", "International/5d+2a", "Special/neol2016", "Special/2of5core"):
                    z.writestr(n + ".txt", "cat\r\nMr.\r\ntwo words\r\ndog&\r\n-ish\r\n")
            self.assertEqual(lists.twelve_dicts(path)["3esl"], {"cat", "dog"})


class Meanings(unittest.TestCase):
    def test_tidy(self):
        self.assertEqual(senses.tidy("  a  thing -- or two ;"), "a thing – or two")
        self.assertEqual(senses.tidy("At the same rate (http://example.org/rate.htm)"), "At the same rate")
        self.assertEqual(senses.tidy("A member of the tall Negroid people of the south"), "A member of the tall people of the south")
        self.assertEqual([senses.says_something(x) for x in (".", "", "ox", "- 1694, R. Burthogge, Essay")], [False, False, True, False])

    def test_definitions_that_need_the_one_before(self):
        for gloss in ("A building of this kind", "To fold in this manner", "The fruit of such a shrub", "Wood of this tree", "Such an organic compound"):
            self.assertFalse(senses.says_something(gloss), gloss)
        for gloss in ("A Swiss house, or a house built in this style", "To deform in such a way that a part moves", "A shrub; the fruit of this shrub", "Toward this place"):
            self.assertTrue(senses.says_something(gloss), gloss)

    def test_a_word_needs_a_meaning(self):
        pool = types.SimpleNamespace(oewn={"ice": []}, wikt={"graystone": [{"s": [{"g": "A building of this kind"}]}], "colour": [{"s": [{"g": "British spelling of color"}]}], "hue": [{"s": [{"g": "A tint"}]}]},
                                     old={"lent": [{"senses": [{"text": "Imp. & p. p. of Lend."}]}], "whilom": [{"senses": [{"text": "Formerly; once."}]}]})
        self.assertEqual([senses.has_meaning(pool, [w]) for w in ("ice", "graystone", "colour", "hue", "lent", "whilom", "none")], [True, False, False, True, False, True, False])
        self.assertTrue(senses.has_meaning(pool, ["colour", "hue"]), "one spelling is enough")

    def rank(self, table, hints={}, order={}, chosen={}, inflected={}):
        """The first meaning of each word after ranking. hints: {word: [(part of speech, definition of Wiktionary, how far from everyday use)]}"""
        s = types.SimpleNamespace(all=table, hints={w: hints.get(w, []) for w in table}, order={w: order.get(w, list(dict.fromkeys(h[0] for h in hints.get(w, [])))) for w in table}, main={},
                                  pool=types.SimpleNamespace(inflected=inflected))
        s.circular = lambda *a: senses.Senses.circular(s, *a)
        senses.Senses.rank(s, Bag(), chosen)
        return {w: s.all[w][0]["gloss"] for w in table if s.all[w]}

    def test_the_main_meaning_is_the_first_of_wiktionary(self):
        forte = lambda count=0: {"forte": [sense("the strong part of a sword blade"), sense("a strong point or talent of a person", count=0), sense("loud", "adjective")], "none": []}
        hints = {"forte": [("noun", "a talent; a strong point", 0), ("noun", "the strong part of a sword blade", 0)]}
        self.assertEqual(self.rank(forte(), hints)["forte"], "a strong point or talent of a person")
        used = forte()
        used["forte"][0]["count"] = 3
        self.assertEqual(self.rank(used, hints)["forte"], "the strong part of a sword blade", "unless people were seen to use another one")
        self.assertEqual(self.rank(forte(), hints, chosen={"forte": ["no such thing", "LOUD"]})["forte"], "loud", "what was chosen by hand comes first")

    def test_a_side_meaning_does_not_come_first(self):
        jug = {"jug": [sense("the quantity contained in a jug"), sense("a large bottle with a narrow mouth")]}
        self.assertEqual(self.rank(jug)["jug"], "a large bottle with a narrow mouth", "a meaning that leads to another one")
        phial = {"phial": [sense("To put a liquid into a phial or as if into a phial.", "verb", src="wiktionary"), sense("a small bottle for a drug")]}
        hints = {"phial": [("noun", "a glass vessel, a small bottle", 0.6), ("verb", "To put a liquid into a phial or as if into a phial.", 0)]}
        self.assertEqual(self.rank(phial, hints)["phial"], "a small bottle for a drug", "a part of speech that WordNet leaves out")
        thee = {"thee": [sense("To address someone as thee, not as you.", "verb", src="wiktionary"), sense("You, the one spoken to.", "pronoun", src="wiktionary", tags=["archaic"], faded=1.0)]}
        self.assertEqual(self.rank(thee, order={"thee": ["pronoun", "verb"]})["thee"], "You, the one spoken to.", "a pronoun may be old")
        self.assertEqual([senses.fading(t) for t in ([], ["transitive"], ["slang"], ["slang", "dated"], ["rare", "obsolete"])], [0, 0, 0.3, 0.6, 1])

    def test_a_form_that_is_a_word_too_does_not_make_a_meaning_circular(self):
        s = types.SimpleNamespace(all={"acoustic": [], "acoustics": []}, pool=types.SimpleNamespace(inflected={"acoustics": {"acoustic": {"plural"}}, "fights": {"fight": {"present"}}}))
        self.assertFalse(senses.Senses.circular(s, "acoustic", "of or relating to the science of acoustics"))
        self.assertTrue(senses.Senses.circular(s, "fight", "one who fights, a fighter by trade"[:14]))

    def test_one_style_for_every_dictionary(self):
        for gloss, shown in [("a steep fall", "A steep fall"), ("A steep fall.", "A steep fall"), ("To end. To kill.", "To end. To kill."), ("pH below 7.", "pH below 7"), ("fish, meat, etc.", "Fish, meat, etc."),
                             ("(of hair) neat", "(of hair) neat"), ("Made in the U.S.", "Made in the U.S.")]:
            self.assertEqual(senses.styled(gloss), shown)

    def test_near_identical_meanings_share_a_group(self):
        s = types.SimpleNamespace(all={"w": [sense("a big river of ice"), sense("a big river of cold ice"), sense("a slow person")], "none": []})
        senses.Senses.group(s, Bag())
        self.assertEqual([x["cluster"] for x in s.all["w"]], [0, 0, 1])

    def frequency(self):
        pool = types.SimpleNamespace(
            zipf={"color": 5.0, "colour": 5.0, "colors": 4.0, "york": 5.4, "yorks": 2.9, "turkey": 4.6, "christmas": 4.9, "app": 5.0, "kyle": 4.2, "comes": 5.4, "come": 5.9, "moved": 5.0, "move": 5.2, "building": 5.1,
                  "build": 5.0, "legs": 4.7, "leg": 4.9, "us": 6.4, "we": 6.7, "kylie": 4.4, "al": 5.2, "bot": 4.1, "psi": 3.7, "caput": 3.6, "nissan": 4.0},
            listed={"app", "color", "turkey", "kylie", "bot", "Christmas"}, separate={"color"}, names={"York", "Kyle", "Kylie", "Turkey"}, oewn={"moved", "building", "legs", "Christmas"},
            twelve={"6of12": {"color", "turkey", "Christmas"}, "3esl": {"building", "come", "move", "us"}, "neol2016": {"app"}, "2of12": {"psi"}},
            inflected={"comes": {"come": {}}, "moved": {"move": {}}, "building": {"build": {}}, "legs": {"leg": {}}, "us": {"we": {}}})
        letters = {"": (90_000_000, 10_000_000), "york": (4, 25_000), "turkey": (1500, 2800), "christmas": (30, 2970), "app": (100, 180), "yorks": (0, 3)}
        return frequency.Frequency(pool, letters, {"building": 120, "legs": 0, "moved": 1})

    def test_a_word_does_not_borrow_the_frequency_of_a_name(self):
        f = self.frequency()
        for spelling, z in [("york", 1.7), ("York", 5.4), ("turkey", 4.14), ("Christmas", 4.9), ("app", 5.0), ("kyle", 1.9), ("Kyle", 4.15), ("kylie", 3.1), ("colour", 5.0), ("zorp", 0)]:
            self.assertAlmostEqual(f.spelling(spelling), z, delta=0.06, msg=spelling)

    def test_a_word_that_few_dictionaries_have_is_rare(self):
        f = self.frequency()
        for word, z in [("al", 1.5), ("bot", 2.5), ("psi", 3.0), ("caput", 3.0), ("Nissan", 2.0), ("Christmas", 4.9), ("app", 5.0), ("color", 5.0)]:
            self.assertAlmostEqual(f.word(word), z, delta=0.06, msg=word)
        self.assertAlmostEqual(f.together("al", ["al", "als"]), 1.5, delta=0.06)

    def test_a_word_does_not_borrow_the_frequency_of_its_twin(self):
        f = self.frequency()
        for word, z in [("comes", 1.5), ("moved", 3.0), ("building", 5.1), ("legs", 2.0), ("us", 6.4), ("come", 5.9)]:
            self.assertAlmostEqual(f.word(word), z, delta=0.06, msg=word)

    def test_frequency_counts_every_spelling(self):
        f = self.frequency()
        d = difficulty.Difficulty(f.pool, None, {"color": "color"}, {"color": {"color", "colour", "colors"}, "zorp": {"zorp"}, "york": {"york", "yorks"}}, f)
        self.assertAlmostEqual(d.zipf("color"), 5.322, places=3)
        self.assertEqual(d.zipf("zorp"), 0)
        self.assertLess(d.zipf("york"), 1.8, "the forms of a word lose to the name what the word loses")

    def test_common_words_are_spread_out_for_learners(self):
        hard, zipf = np.array([-5.0, -5.0, -4.6, -2.0, 1.5]), np.array([7.5, 5.0, 3.0, 5.0, 1.0])
        np.testing.assert_allclose(difficulty.Difficulty.for_learners(hard, zipf), [-13.58, -7.58, -3.5, -2.0, 1.5], atol=0.01)

    def test_a_frequency_that_does_not_fit_the_word(self):
        # listed words: the harder, the rarer. "avant" is met as often as "spore" but is as hard as "tun"
        hard = np.concatenate([np.repeat([-2.75, -1.25, 0.25], 30), [-1.25, 3.25]])
        zipf = np.concatenate([np.repeat([3.0, 2.0, 1.5], 30), [3.0, 3.0]])
        listed = np.array([True] * 90 + [False] * 2)
        np.testing.assert_allclose(difficulty.usual_frequency(hard, zipf, listed)[[0, 30, 60, 90, 91]], [3.0, 2.0, 1.5, 2.0, 0.6])

    def test_what_to_learn_first(self):
        first = lambda hard, zipf, evidence, tier: float(difficulty.usefulness(np.array([hard]), np.array([zipf]), np.array([evidence]), np.array([tier]))[0])
        self.assertGreater(first(0, 3, 3, 0), first(0, 2, 3, 0), "the word met more often")
        self.assertGreater(first(0, 3, 3, 0), first(0, 3, 0, 0), "the word that more dictionaries have")
        self.assertGreater(first(0, 0, 0, 0), first(1, 0, 0, 0), "the word that more people know")
        self.assertGreater(first(0, 0, 0, 0), first(0, 0, 0, 2), "the living word")

    def test_the_ability_that_goes_with_a_share_of_words(self):
        hard = np.linspace(-6, 6, 500)
        for share in (0.1, 0.5, 0.9):
            self.assertAlmostEqual(difficulty.known(difficulty.ability_for(share, hard), hard), share, places=4)

    def test_native_speakers_are_on_the_scale(self):
        with open(os.path.join(HERE, "difficulty.json"), encoding="utf-8") as f:
            natives = json.load(f)["natives"]
        self.assertTrue(all(a < b < c for a, b, c in natives.values()))
        self.assertTrue(all(young < old for young, old in zip(natives["20"], natives["60"])), "people learn words all their lives")

    def test_the_fitted_model_ranks_words_as_people_do(self):
        with open(os.path.join(HERE, "difficulty.json"), encoding="utf-8") as f:
            report = json.load(f)["report"]
        self.assertGreater(report["correlation"], 0.8)
        judged = difficulty.read_judged(os.path.join(HERE, "judged.tsv"))
        self.assertTrue(len(judged) >= 200 and all(0 < p < 1 for p in judged.values()))


class Graded(unittest.TestCase):
    def test_levels(self):
        with tempfile.NamedTemporaryFile("w", suffix=".csv", delete=False, encoding="utf-8") as f:
            f.write("headword,pos,CEFR\ncolour/color,noun,A1\nrun,verb,B1\nran,verb,A2\ntwo words,noun,A1\nobdurate,adjective,C2\n")
        self.assertEqual(graded.read_levels([f.name], {"color": 0, "run": 0, "obdurate": 0}, {"ran": "run", "colour": "color"}), {"color": 1, "run": 2, "obdurate": 6})
        os.unlink(f.name)

    def test_exams(self):
        rows = graded.read_exams(os.path.join(HERE, "exams.tsv"))
        self.assertGreaterEqual(len({r[0] for r in rows}), 8, "countries")
        self.assertTrue(all(r[5].startswith("https://") and r[4].endswith(".") for r in rows))
        self.assertTrue(all(1 <= r[3] <= 6 if graded.KINDS[r[2]] == "level" else 1000 <= r[3] <= 20_000 for r in rows))
        self.assertEqual(graded.SIZES, sorted(graded.SIZES))


class Parts(unittest.TestCase):
    def test_word_parts(self):
        self.assertEqual(roots.spellings("sol- (sun)"), ["sol"])
        self.assertEqual(roots.spellings("ad-, ac-"), ["ad", "ac"])
        rows = [("dur-", "root", "Latin", "hard, last", ["obdurate", "during"])]
        heads = {"obdurate": 0, "obdurately": 0, "during": 0}
        self.assertEqual(roots.link(rows, heads, {}, {"obdurate": "obdurate", "obdurately": "obdurate", "during": "during"}), {"obdurate": [0], "obdurately": [0], "during": [0]})

    def test_the_file_of_word_parts(self):
        rows = roots.read(os.path.join(HERE, "roots.tsv"))
        self.assertGreater(len(rows), 400)
        self.assertEqual({r[1] for r in rows}, {"prefix", "root", "suffix"})
        self.assertEqual(len({(r[0], r[3]) for r in rows}), len(rows), "no part is listed twice with one meaning")
        self.assertTrue(all(len(r[4]) >= 2 and all(r[:4]) for r in rows))

    def test_made_up_words(self):
        self.assertEqual(pseudowords.problems(["plonty", "house", "mave", "mave"], {"house"}, {"plenty", "house"}), ["house", "mave", "plonty"])
        self.assertGreaterEqual(len(pseudowords.read(os.path.join(HERE, "pseudowords.txt"))), 200)


class Writing(unittest.TestCase):
    """A small database is written, checked, then damaged in several ways that the checks must notice."""

    def setUp(self):
        self.folder = tempfile.TemporaryDirectory()
        self.path = os.path.join(self.folder.name, "small.sqlite")
        with open(os.path.join(HERE, "sources.json"), encoding="utf-8") as f:
            sources = json.load(f)["sources"]
        glosses = {"abate": "To become less", "storm": "A violent weather event", "grow": "To become larger", "shrink": "To become smaller", "growth": "The act of growing"}
        words = list(glosses)
        table = {w: [dict(sense(g, "verb" if g.startswith("To") else "noun"), cluster=0, brief=len(g), syn_words=set(), ant_words=set())] for w, g in glosses.items()}
        table["grow"][0]["ant_words"] = {"shrink"}
        head = {w: w for w in words} | {"growth": "grow"}
        text = "The noise of the crowd abated when the storm broke over us."
        self.meta = writer.write(self.path, {
            "heads": {w: 0 for w in words}, "head_of": head, "zipf": (use := {"abate": 2.4, "storm": 4.5, "grow": 5.1, "shrink": 3.5, "growth": 4.8}), "useful": use,
            "difficulty": {w: 0.0 for w in words}, "field": {w: 0 for w in words}, "field_given": {"storm"}, "field_names": ["Nature"], "offensive": set(), "sources": sources,
            "senses": table, "test": {w: 0 for w in words}, "near": {"abate": (["grow", "shrink"], 0), "storm": ([], 0)}, "against": {"grow": ["abate"]},
            "misuse": {"shrink": [("storm", "The storm broke over the whole valley at night.")]},
            "examples": {"abate": [(0, text, 23, 6, "oewn", "", 0.4, "past", ["shrink", "grow", "storm"])], "storm": [(None, "The storm broke over the whole valley at night.", 4, 5, "gutenberg", "A. Writer, A Book", 0.2, None, [])]},
            "source_bits": {w: 1 for w in words}, "forms": {"abate": {"past": ["abated"], "participle": ["abated"]}}, "ipa": {}, "origin": {}, "old_entries": {"abate": "v. To lessen."},
            "roots": [("grow", "root", "Old English", "become larger", [])], "word_roots": {"grow": [0], "growth": [0]},
            "passages": [{"text": "They grow and shrink, abate and storm.", "credit": "A. Writer, A Book", "difficulty": 0.1,
                          "gaps": [("grow", 5, 4, None), ("shrink", 14, 6, None), ("abate", 22, 5, None), ("storm", 32, 5, None)]}],
            "pseudowords": pseudowords.read(os.path.join(HERE, "pseudowords.txt")), "cefr": {"storm": 3},
            "exams": [("France", "School", 1, 4, None, None, "A level.", "https://example.org/a"), ("United States", "20-year-olds", 2, 50, 30, 70, "A study.", "https://example.org/b")],
        }, "test")

    def tearDown(self):
        self.folder.cleanup()

    def check(self, damage=None):
        db = sqlite3.connect(self.path)
        if damage:
            db.execute(damage)
            db.commit()
        c = verify.Check(db)
        for part in (c.tables, c.words, c.options, c.sentences, c.the_rest):
            part()
        db.close()
        return set(c.errors)

    def test_a_good_database_passes(self):
        self.assertEqual(self.check(), set())
        self.assertEqual((self.meta["core_words"], self.meta["core_families"]), (5, 4))

    def test_words_are_in_order_of_use(self):
        db = sqlite3.connect(self.path)
        self.assertEqual([r[0] for r in db.execute("SELECT text FROM word ORDER BY id")], ["grow", "growth", "storm", "shrink", "abate"])
        db.close()

    def test_lists_of_words(self):
        for ids in ([1], [127, 128, 300], [152_000, 1, 99]):
            self.assertEqual(verify.numbers(writer.varints(ids)), ids)
        self.assertIsNone(writer.varints([]))
        self.assertEqual(verify.numbers(None), [])

    def test_damage_is_noticed(self):
        for damage, rule in [
            ("UPDATE example SET start = start + 1 WHERE id = (SELECT min(id) FROM example WHERE form IS NOT NULL)", "a sentence uses its word where it says"),
            ("UPDATE example SET form = 1 WHERE form IS NOT NULL", "the form of the word in a sentence is right"),
            ("INSERT INTO link VALUES (5, 0, 0, 1)", "no wrong option is a relative or a synonym"),
            ("UPDATE word SET flags = 1 WHERE text = 'grow'", "no offensive word is a wrong option"),
            ("UPDATE word SET against = x'04' WHERE text = 'grow'", "no wrong option is an opposite too"),
            ("UPDATE word SET flags = 0 WHERE text = 'abate'", "a word is marked when it can be asked in context"),
            ("UPDATE example SET text = replace(text, 'over us', 'over- head') WHERE source = 0", "no word is cut in two"),
            ("UPDATE example SET text = replace(text, 'crowd', 'ſhips') WHERE source = 0", "sentences are in the print of today"),
            ("UPDATE sense SET gloss = 'to become less.' WHERE word = 5", "definitions have one style"),
            ("UPDATE word SET head = 2 WHERE text = 'abate'", "a family has one head"),
            ("UPDATE word SET test = 4 WHERE text = 'storm'", "the tested meaning exists"),
            ("DELETE FROM sense WHERE word = 3", "a word has a meaning"),
            ("UPDATE source SET licence = '' WHERE id = 'oewn'", "every source has a licence, a link and a credit"),
            ("UPDATE meta SET value = '9' WHERE key = 'words'", "the counts in meta are right"),
            ("INSERT INTO pseudoword VALUES ('storm')", "made-up words are not words"),
            ("UPDATE gap SET start = 6 WHERE start = 5", "the gaps of a passage are right"),
            ("DELETE FROM gap WHERE start = 5", "a passage has at least four gaps"),
            ("UPDATE word SET useful = 0 WHERE id = 1", "words are numbered by usefulness"),
            ("UPDATE word SET cefr = 7 WHERE text = 'storm'", "a word has a CEFR level from A1 to C2, or none"),
            ("UPDATE exam SET source = 'a book' WHERE id = 1", "an exam has a number that makes sense, and a source"),
            ("UPDATE exam SET low = 60 WHERE id = 2", "an exam has a number that makes sense, and a source"),
            ("UPDATE example SET credit = NULL WHERE source = 3", "book sentences name their book"),
        ]:
            with self.subTest(rule):
                self.assertIn(rule, self.check(damage))
            self.tearDown()
            self.setUp()

    def test_words_that_can_be_asked_in_context(self):
        for fit, shows in [(9, False), (10, True)]:
            self.assertEqual(writer.shows_use("The storm broke over the whole valley.", None, fit), shows)
        self.assertFalse(writer.shows_use("The storm broke.", None, 90))
        # three clearly different meanings and a sentence that belongs to one of them make a question too
        damage = "INSERT INTO sense SELECT word, 7 + n, pos, gloss, labels, source, 7 + n, brief FROM sense, (SELECT 1 n UNION SELECT 2) WHERE word = (SELECT id FROM word WHERE text = 'storm'); "
        db = sqlite3.connect(self.path)
        db.executescript(damage + "UPDATE example SET sense = 0 WHERE sense IS NULL")
        db.close()
        self.assertEqual(self.check(), {"a word is marked when it can be asked in context"})


if __name__ == "__main__":
    unittest.main(verbosity=1)
