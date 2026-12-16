"""Generate the sparse elemental index alongside the frozen V2 catalog."""
import json
import re
from functools import lru_cache
from collections import Counter
from pathlib import Path
from random import Random

DATA = Path(__file__).resolve().parents[2] / "data"
# Each row lists literal, related, then figurative meanings.
FAMILIES = {
    "fire": ("fire flame inferno blaze burn ember heat lava hot ignite fiery wildfire",
             "charcoal oven summer furnace smoke ash volcano coal", "passion anger angry mad rage fury"),
    "water": ("water sea river lake ocean rain wet flood wave dew stream splash tide pond",
              "boat ship liquid swim fish drink juice", "tears sorrow"),
    "ice": ("ice frost cold snow blizzard freeze frozen chill hail icy",
            "winter fridge glacier polar", "aloof"),
    "lightning": ("lightning thunder spark electricity voltage electric shock storm",
                  "battery wire cable circuit electron", "eureka genius"),
    "nature": ("tree grass leaf vine flower forest plant thorn poison venom root",
               "cat dog animal bird ant bee wolf seed wood", "motherly nurture"),
    "earth": ("rock stone earth soil sand dirt mud quake clay dust",
              "brick castle mountain metal iron gold quartz", "sturdy resolve"),
    "wind": ("wind gust breeze air tornado gale hurricane blow",
             "sail kite fly wing flight", "freedom whisper yeet"),
}
ROOTS = {
    "geological_formation.n.01": ("earth", 2), "soil.n.02": ("earth", 2),
    "fuel.n.01": ("fire", 2), "petroleum.n.01": ("fire", 2),
    "motor_vehicle.n.01": ("lightning", 1), "electricity.n.01": ("lightning", 3),
    "plant_part.n.01": ("nature", 2), "body_of_water.n.01": ("water", 3),
    "animal.n.01": ("nature", 2), "plant.n.02": ("nature", 3),
    "liquid.n.01": ("water", 2),
    "wind.n.01": ("wind", 3), "mineral.n.01": ("earth", 2),
    "rock.n.02": ("earth", 3), "watercraft.n.01": ("water", 2),
    "fire.n.01": ("fire", 3), "electrical_device.n.01": ("lightning", 2),
    "snow.n.01": ("ice", 3), "rain.n.01": ("water", 3),
}
OVERRIDES = {word: (element, 3 - i) for element, groups in FAMILIES.items()
             for i, group in enumerate(groups) for word in group.split()}
NEUTRAL = set("the and for would had will that was can may might could should are its you".split())


def delivery(word):
    if word[0] == word[-1]:
        return "aura"
    if len(set(word)) < len(word):
        return "blast"
    return "beam" if len(word) >= 5 else "projectile"


# Restrict definition evidence to concrete cues. Figurative seeds like
# "resolve" are useful on their own but noisy inside unrelated glosses.
CUES = {
    "fire": "fire flame flames burning burn ignite combustion petroleum gasoline flare heat lava volcanic fuel combustible hydrocarbons",
    "water": "water liquid droplets drops precipitation rainwater ocean sea rain river lake aquatic underwater moisture wet",
    "ice": "ice frozen freezing snow frost glacier cold",
    "lightning": "lightning electricity electric electrical electronic magnetic voltage",
    "nature": "plant plants animal animals bird tree flower leaves insect forest vegetation",
    "earth": "ridge valley rocks rock stone soil sand clay earth mountain mineral metal",
    "wind": "wind winds breeze gust tornado airflow airborne",
}
GLOSS = {cue: element for element, cues in CUES.items() for cue in cues.split()}


@lru_cache(None)
def evidence(sense):
    for node in [sense, *sense.closure(lambda s: s.hypernyms())]:
        if node.name() in ROOTS:
            return ROOTS[node.name()]
    gloss = sense.definition().partition(" not ")[0]
    if "natural periods" in gloss:
        return "nature", 1
    tokens = re.findall(r"\b[a-z]+\b", gloss)
    hits = Counter(GLOSS[token] for token in tokens if token in GLOSS)
    if hits:
        element, count = hits.most_common(1)[0]
        return element, min(2, count)
    for synonym in sense.lemma_names():
        if synonym in GLOSS:
            return GLOSS[synonym], 1
    return None


POS = dict(n="noun", v="verb", a="adjective", s="adjective", r="adverb")


def choose(word):
    """Choose one reading and its element together, independently for each word."""
    from nltk.corpus import wordnet as wn

    forms = {wn.morphy(word, pos) for pos in "nvar"}
    readings = []
    for sense in wn.synsets(word):
        counts = [lemma.count() for lemma in sense.lemmas() if lemma.name() in forms]
        if counts:
            readings.append((max(counts), sense))
    readings.sort(key=lambda pair: -pair[0])
    fixed = OVERRIDES.get(word)
    best = None
    strength = -1
    # Avoid obscure meanings. A single passing keyword is only reliable
    # in a common gloss, but a category or multiple cues can win outright.
    for i, (count, sense) in enumerate(readings[:4]):
        match = evidence(sense)
        score = match[1] if match else 0
        if fixed and (not match or match[0] != fixed[0]):
            score = 0
        if i and score == 1 and count * 4 < max(1, readings[0][0]):
            continue
        if score > strength:
            strength = score
            best = sense
    result = fixed or (evidence(best) if best else None)
    return best, None if word in NEUTRAL else result


def generate():
    words = (DATA / "dictionary.txt").read_text().splitlines()
    source = json.loads((DATA / "words.json").read_text())
    index, definitions = {}, {}
    for word in words:
        sense, match = choose(word.lower())
        if sense:
            definitions[word] = f"({POS[sense.pos()]}) {sense.definition()}"
        if match:
            index[word] = match
    print("Definitions", len(definitions))
    payload = {"version": 2, "entries": index, "definitions": definitions}
    (DATA / "elements.json").write_text(json.dumps(payload, separators=(",", ":")) + "\n")
    print(Counter(map(delivery, words)), Counter(e for e, _ in index.values()))
    rng = Random(42)
    bag = "AAAAAAAAABBCCDDDDEEEEEEEEEEEEFFGGGHHIIIIIIIIIJKLLLLMMNNNNNNOOOOOOOOPPQRRRRRRSSSSTTTTTTUUUUVVWWXYYZ"
    racks = Counter()
    common = [(Counter(x["word"]), index[x["word"]][0]) for x in source["words"]
              if x["word"] in index and x["zipf"] >= 4]
    for _ in range(500):
        rack = Counter(rng.choice(bag if i % 3 else "AEIOU") for i in range(10))
        racks[len({element for letters, element in common if letters <= rack})] += 1
    print("Distinct common elements per natural rack", racks)


if __name__ == "__main__":
    generate()
