"""Generate the sparse elemental index alongside the frozen V2 catalog."""
import json
import re
from collections import Counter
from functools import lru_cache
from pathlib import Path

from wordfreq import zipf_frequency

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
OVERRIDES = {word: (element, 3 - i) for element, groups in FAMILIES.items()
             for i, group in enumerate(groups) for word in group.split()}
NEUTRAL = set("the and for would had will that was can may might could should are its you not "
              "has have some any other all only our their into through than out who why what when "
              "where how such from this these those".split())


# A concept can match a precise WordNet category (including descendants)
# or a word in the chosen sense. Passing mentions carry less weight.
# Element, strength, bridge, categories, vocabulary.
CONCEPTS = [
    ("earth", 3, "ground", "geological_formation.n.01 soil.n.02 mineral.n.01 rock.n.02",
     "ridge valley rocks rock stone soil sand clay earth mountain mineral metal ground land "
     "underground terrain iron steel gold weight"),
    ("earth", 3, "construction", "building.n.01 structure.n.01",
     "build construction building structure wall foundation house road material brick tool built"),
    ("earth", 2, "ground", "",
     "stable stability strength hard durable steady reliable support supporting stand balance"),
    ("earth", 2, "ground", "material.n.01", ""),
    ("earth", 1, "ground", "geographical_area.n.01 region.n.03",
     "mass sturdy strong territory geographical region district path brown depth"),
    ("earth", 1, "construction", "skilled_worker.n.01 laborer.n.01 implement.n.01",
     "worker labor manufacture industry industrial production"),
    ("fire", 3, "combustion", "fire.n.01 fuel.n.01 petroleum.n.01 burn.v.01",
     "fire flame flames burning burn ignite combustion petroleum gasoline flare lava volcanic "
     "fuel combustible hydrocarbons blaze smoke explosive explosion coal ash fiery"),
    ("fire", 3, "heat", "",
     "heat heating hot warmth thermal sunlight radiant molten furnace oven cook cooking baked "
     "roasting"),
    ("fire", 3, "fury", "anger.n.01 attack.n.01 weapon.n.01 military_unit.n.01 soldier.n.01",
     "rage fury fierce angry anger violent violence enemy soldier army troops warrior weapon "
     "attack attacking combat battle fight fighting war warfare military destruction destroy "
     "destructive aggression aggressive hostile hostility cruel revenge hatred hate"),
    ("fire", 2, "conflict", "contestant.n.01 fight.v.02 wrong.v.01 victimize.v.01 competition.n.01",
     "conflict struggle rebel opposition oppose dispute argue challenge defeat damage dangerous "
     "danger threat threaten hurt injury punishment"),
    ("fire", 2, "passion", "desire.n.01 exhilaration.n.01",
     "desire passion passionate intense excitement excited excite enthusiasm eager love affection "
     "romantic ambition courage brave energy vigorous ardent zeal lust powerful forceful "
     "emotional pleasure joy joyful delighted happiness competition competitive victory win "
     "success determination pain painful upset fear anxiety furious distress"),
    ("fire", 1, "spark", "arouse.v.01 creator.n.02 creation.n.02",
     "inspire creative create creation invent motivate motivation stimulate provoke"),
    ("fire", 1, "heat", "dish.n.02 cook.v.02",
     "kitchen spicy pepper red orange yellow shining glow sunshine sun dry dried"),
    ("ice", 3, "cold", "snow.n.01 coldness.n.03",
     "ice frozen freezing freeze snow frost glacier cold cool winter chill icy polar arctic "
     "temperature cooling crystal crystalline pale white silver"),
    ("ice", 3, "stillness", "stop.v.01 inactivity.n.03 sleep.n.01",
     "stop stopping cease halt motionless stationary inactive inactivity rest sleep sleeping calm "
     "quiet silence silent peaceful tranquility slow slowly delay wait pause rigid static "
     "stiff numb die dead death lifeless permanent unchanged unchanging"),
    ("ice", 3, "restraint", "restraint.n.06 prevent.v.01",
     "restrain restraint restrict restricted restriction limit prevent preventing forbid refuse "
     "deny reject block barrier bind confine prison locked lock closed shut strict prohibit "
     "control suppress inhibition inhibit"),
    ("ice", 2, "insulation", "outerwear.n.01 sweater.n.01 scarf.n.01 blanket.n.01",
     "insulation coat fur wool blanket shield waterproof mitten gloves woolen"),
    ("ice", 2, "isolation", "",
     "isolated isolation alone separate separated separation apart distant remote distance lonely "
     "detached withdraw avoid absence absent empty loneliness indifferent indifference "
     "unemotional reserved concealed hidden secret"),
    ("ice", 2, "preservation", "protect.v.01",
     "preserve preservation protect protection protective guard retain store storage secure "
     "safety safe defense shelter resist resistant maintain"),
    ("ice", 1, "restraint", "control.v.01 restraint.n.01",
     "law legal ban permission authority enforce rule regulation obligation punish penalty arrest "
     "prohibition order command constraint boundary refusal confinement paralysis immobilize "
     "narrow tight severe harsh brittle sharp clear transparent"),
    ("lightning", 3, "electricity", "electricity.n.01 electrical_device.n.01 electronic_equipment.n.01",
     "lightning thunder electricity electric electrical electronic magnetic voltage battery "
     "circuit"),
    ("lightning", 3, "technology", "",
     "network digital computer radio television telephone signal engine motor machine mechanical "
     "technology equipment"),
    ("lightning", 2, "technology", "device.n.01",
     "technical automatic machinery"),
    ("lightning", 2, "speed", "",
     "fast rapid quick quickly rapidly sudden suddenly speed swift flash bright instant surprise "
     "shock"),
    ("lightning", 2, "insight", "science.n.01 expert.n.01",
     "intelligence intelligent clever skill skilled knowledge thinking mental mind brain ideas "
     "idea thought understanding think science scientific mathematical calculate study learn "
     "learning understand reasoning memory remember recognize discover perception"),
    ("lightning", 1, "insight", "evaluate.v.02 intellectual.n.01",
     "judge intellect logic mathematics optics transmission data code program software analysis "
     "precision research"),
    ("lightning", 1, "technology", "motor_vehicle.n.01",
     ""),
    ("nature", 3, "life", "plant.n.02 animal.n.01 plant_part.n.01",
     "plant plants animal animals bird tree flower insect forest vegetation grass leaf seed fruit "
     "wild wood woodland garden crop"),
    ("nature", 3, "growth", "organic_process.n.01",
     "growth grow growing nurture mother birth reproduction offspring young heal healing health "
     "medicine medical disease organic biological living cells tissue"),
    ("nature", 1, "life", "body_part.n.01 relative.n.01",
     "life family parent child baby green"),
    ("water", 3, "liquid", "liquid.n.01 body_of_water.n.01 watercraft.n.01 rain.n.01 beverage.n.01",
     "water liquid drip droplets drops precipitation rainwater ocean sea rain river lake aquatic "
     "underwater moisture wet fluid juice milk wine beer alcohol blood drink drinking swimming "
     "swim tears sweat"),
    ("water", 3, "tides", "",
     "tide tidal marine coastal coast shore beach waves boat ship sailing sail fishing flood "
     "stream waterfall harbor maritime naval"),
    ("water", 1, "flow", "travel.v.01",
     ""),
    ("water", 2, "flow", "flow.v.01 traveler.n.01",
     "flow flowing pour wash washing clean cleaning dissolve absorb smooth continuous gradual "
     "gradually flexible adapt changeable transfer exchange circulation curved curve rolling "
     "spread movement passage travel traveling transport route channel"),
    ("water", 2, "tears", "sadness.n.01",
     "sad sadness grief sorrow weep crying suffering sympathy emotion feelings feeling mood "
     "compassion"),
    ("water", 1, "flow", "change_of_state.n.01 transfer.v.02",
     "moving motion bend blue slide journey"),
    ("wind", 3, "air", "wind.n.01",
     "wind winds breeze gust tornado airflow airborne air gas atmosphere atmospheric sky breath "
     "breathing breathe flying fly flight aircraft wing wings cloud feather floating"),
    ("wind", 3, "sound", "auditory_communication.n.01 music.n.01",
     "sound noise hearing hear music musical song singing sing voice tone loud cry rhythm "
     "instrument whisper"),
    ("wind", 1, "voice", "express.v.02 inform.v.01 communicator.n.01",
     "communicate message report news announce statement tell address listen broadcast"),
    ("wind", 2, "breath", "talk.v.02 speech_act.n.01 speaker.n.01",
     "speak speaking spoken speech say talk conversation pronounce language oral verbal utter "
     "expression express call freedom free release escape"),
]

POS = dict(n="noun", v="verb", a="adjective", s="adjective", r="adverb")
ROOTS = {}
CUES = {}
for element, strength, bridge, roots, cues in CONCEPTS:
    for root in roots.split():
        ROOTS[root] = (element, strength, bridge)
    for cue in cues.split():
        assert cue not in CUES, cue
        CUES[cue] = (element, strength, bridge)


DIRECT_CUES = set("sound air ground military disease flight music voice breath blood winter stone heat".split())
LITERAL = {"combustion", "liquid", "cold", "electricity"}


def match_sense(name, gloss, synonyms, ancestors):
    # Literal evidence takes precedence over more generic categories.
    candidates = []
    for root in [name, *ancestors]:
        if root in ROOTS:
            element, score, bridge = ROOTS[root]
            candidates.append((element, score, root.split(".")[0].replace("_", " "), bridge))
            break
    if "natural periods" in gloss:
        return "nature", 2, "natural periods", "growth"
    head = synonyms[0]
    if head in CUES:
        element, score, bridge = CUES[head]
        candidates.append((element, score, head, bridge))
    hits = {}
    for token in re.findall(r"\b[a-z]+\b", gloss.partition(" not ")[0]):
        if token in CUES:
            element, score, bridge = CUES[token]
            hits.setdefault((element, bridge), {})[token] = score
    if hits:
        (element, bridge), group = max(hits.items(), key=lambda item: sum(item[1].values()))
        score = min(max(group.values()), len(group))
        if (bridge in LITERAL or DIRECT_CUES.intersection(group)) and max(group.values()) == 3:
            score = min(3, score + 1)
        candidates.append((element, score, next(iter(group)), bridge))
    # Two independent weak signals for the same element reinforce each other.
    if len(candidates) > 1 and all(m[1] == 1 for m in candidates):
        for element, _, cue, bridge in candidates:
            if any(e == element and other != cue for e, _, other, _ in candidates):
                return element, 2, cue, bridge
    return max(candidates, key=lambda m: (m[1], m[3] in LITERAL), default=None)


@lru_cache(None)
def evidence(sense):
    ancestors = sense.closure(lambda s: sorted(s.hypernyms(), key=lambda h: h.name()))
    match = match_sense(sense.name(), sense.definition(), sense.lemma_names(),
                        [node.name() for node in ancestors])
    if match:
        return match
    # Only follow an explicit, unambiguous WordNet link to a concept cue.
    related = {link.name() for lemma in sense.lemmas()
               for link in lemma.pertainyms() + lemma.derivationally_related_forms()
               if link.name() in CUES}
    if len(related) == 1:
        cue = related.pop()
        element, score, bridge = CUES[cue]
        return element, max(1, score - 1), cue, bridge


def readings(word):
    from nltk.corpus import wordnet as wn

    forms = {wn.morphy(word, pos) for pos in "nvar"}
    ranked = []
    for sense in wn.synsets(word):
        counts = [lemma.count() for lemma in sense.lemmas() if lemma.name() in forms]
        if counts:
            ranked.append((max(counts), sense))
    ranked.sort(key=lambda pair: -pair[0])
    for i, (count, sense) in enumerate(ranked[:4]):
        # For untagged entries prefer a headword over an abbreviation or alias.
        headword = not ranked[0][0] and i == 1 and sense.lemma_names()[0] in forms
        # Some familiar literal categories (e.g. petroleum) lack tagged uses.
        # Require a common category name and the lemma in its own definition.
        literal = (sense.name() in ROOTS and ROOTS[sense.name()][1] == 3
                   and zipf_frequency(sense.lemma_names()[0], "en") >= 3.8
                   and forms.intersection(re.findall(r"\b[a-z]+\b", sense.definition())))
        if not i or headword or literal or (count and count * 8 >= ranked[0][0]):
            yield sense, evidence(sense)


def choose(word, options, prevalence):
    if word in NEUTRAL:
        return options[0][0], None
    if word in OVERRIDES:
        element, score = OVERRIDES[word]
        sense, match = next(((s, m) for s, m in options if m and m[0] == element), options[0])
        bridge = match[3] if match and match[0] == element else element
        return sense, (element, score, word, bridge)

    def priority(option):
        match = option[1]
        if not match:
            return 0, 0
        element, score = match[:2]
        return score, -prevalence[element]

    # A passing mention in a secondary definition is insufficient.
    eligible = [options[0]]
    eligible.extend(o for o in options[1:] if o[1] and o[1][1] >= 2)
    return max(eligible, key=priority)


def generate():
    words = (DATA / "dictionary.txt").read_text().splitlines()
    candidates = {word: list(readings(word.lower())) for word in words}
    # Measure eligible matches once, so the tie-break is independent of dictionary order.
    counts = Counter(m[0] for options in candidates.values()
                     for i, (_, m) in enumerate(options) if m and (not i or m[1] >= 2))
    index, definitions, reasons = {}, {}, {}
    for word, options in candidates.items():
        if options:
            sense, match = choose(word.lower(), options, counts)
            definitions[word] = f"({POS[sense.pos()]}) {sense.definition()}"
        elif word.lower() in OVERRIDES:
            element, score = OVERRIDES[word.lower()]
            match = element, score, word.lower(), element
        else:
            continue
        if match:
            element, score, cue, bridge = match
            index[word] = element, score
            steps = [part for part in (cue, bridge) if part != element]
            reasons[word] = " → ".join(dict.fromkeys([*steps, element]))
    # Supplement display text only after all gameplay decisions are final.
    supplements = json.loads(Path(__file__).with_name("preview_glosses.json").read_text())
    for word, gloss in supplements.items():
        if word not in candidates:
            raise ValueError(f"Unknown preview word {word}")
        definitions.setdefault(word, gloss)
    payload = {"version": 3, "entries": index, "definitions": definitions, "reasons": reasons}
    (DATA / "elements.json").write_text(json.dumps(payload, separators=(",", ":")) + "\n")
    print("Definitions", len(definitions), "elemental", len(index))
    print(Counter(e for e, _ in index.values()), Counter(s for _, s in index.values()))


if __name__ == "__main__":
    generate()
