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
    "fire": "fire flame flames burning burn ignite combustion heat lava volcanic fuel combustible hydrocarbons",
    "water": "water ocean sea rain river lake aquatic underwater moisture wet",
    "ice": "ice frozen freezing snow frost glacier cold",
    "lightning": "lightning electricity electric electrical electronic magnetic voltage",
    "nature": "plant plants animal animals bird tree flower leaves insect forest vegetation",
    "earth": "rock stone soil sand clay earth mountain mineral metal",
    "wind": "wind winds breeze gust tornado airflow airborne",
}
GLOSS = {cue: element for element, cues in CUES.items() for cue in cues.split()}


@lru_cache(None)
def evidence(sense):
    for node in [sense, *sense.closure(lambda s: s.hypernyms())]:
        if node.name() in ROOTS:
            return ROOTS[node.name()]
    tokens = re.findall(r"\b[a-z]+\b", sense.definition())
    hits = Counter(GLOSS[token] for token in tokens if token in GLOSS)
    if hits:
        element, count = hits.most_common(1)[0]
        return element, min(2, count)
    return None


def classify(word, selected):
    from nltk.corpus import wordnet as wn

    word = word.lower()
    if word in NEUTRAL:
        return None
    if word in OVERRIDES:
        return OVERRIDES[word]
    senses = wn.synsets(word)
    if not senses:
        return None
    # Reuse the embedding pipeline's selected definition when it matches.
    sense = next((s for s in senses if s.definition() == selected), senses[0])
    for lemma in sense.lemmas():
        if lemma.name().lower() == word and lemma.name() != word:
            continue
        if lemma.name() in OVERRIDES and lemma.name() == wn.morphy(word):
            return OVERRIDES[lemma.name()]
    # Strong category evidence can beat a passing mention in the selected
    # gloss. Prefer the selected sense on ties and discount alternate senses.
    best = evidence(sense)
    if sense not in senses[:3] and best and best[1] == 1:
        best = None
    for other in senses[:3]:
        if other == sense:
            continue
        match = evidence(other)
        if match and (other == senses[0] or match[1] >= 2) and (not best or match[1] > best[1]):
            best = match
    return best


def generate():
    words = (DATA / "dictionary.txt").read_text().splitlines()
    source = json.loads((DATA / "words.json").read_text())
    selected = {x["word"]: x["definitions"][x["selected_sense"]] for x in source["words"]
                if x["definitions"]}
    index = {w: result for w in words if (result := classify(w, selected.get(w)))}
    payload = {"version": 1, "entries": index}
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
