#!/usr/bin/env python3
"""Generate and inspect the Lexicon TD catalog using local CPU embeddings."""

from __future__ import annotations

import argparse
from collections import Counter
import json
from pathlib import Path
import re
import sys


ROOT = Path(__file__).resolve().parents[2]
CONFIG_PATH = Path(__file__).with_name("config.json")
OUTPUT_PATH = ROOT / "data" / "words.json"
OVERRIDES_PATH = Path(__file__).with_name("overrides.json")
ASCII_WORD = re.compile(r"[A-Z]{3,}")
EFFECTS = ("physical", "poison", "burn", "slow", "knockback", "stun")
DELIVERIES = ("projectile", "aura", "beam", "pulse")
MODIFIERS = ("pierce", "critical", "spread")
DEFAULT = (["physical"], "projectile", "")
POINTS = {
    **dict.fromkeys("AEILNORSTU", 1), **dict.fromkeys("DG", 2),
    **dict.fromkeys("BCMP", 3), **dict.fromkeys("FHVWY", 4), "K": 5,
    **dict.fromkeys("JX", 8), **dict.fromkeys("QZ", 10),
}

CURATED_WORDS = [
    "ACID", "ASH", "BLADE", "BLAST", "BLIGHT", "BLOOM", "BOLT", "BRAMBLE",
    "BRINE", "BUBBLE", "CINDER", "CLAY", "CLOUD", "COIL", "COMET", "CRAG",
    "DART", "DUSK", "EMBER", "FANG", "FIRE", "FLARE", "FLINT", "FLOOD",
    "FROST", "GALE", "GLOOM", "GLYPH", "GRANITE", "GRAVITY", "HAIL", "HARBOR",
    "ICE", "IRON", "LAVA", "LEAF", "LIGHT", "MAGNET", "MIST", "MOSS", "MUD",
    "NEEDLE", "NOVA",
    "PEBBLE", "PETAL", "PLAGUE", "QUAKE", "RIFT", "ROOT", "RUST", "SALT",
    "SHARD", "SHOCK", "SLIME", "SMOKE", "SPARK", "SPORE", "STONE", "THORN",
    "TIDE", "VENOM", "VINE", "VOID", "VORTEX", "WAVE", "WIND", "WRAITH",
    "POISON", "FART", "BLIZZARD", "SNIPER", "HARPOON", "TRAMPOLINE", "PERHAPS", "RAT",
    "LIGHTNING", "FROG", "BLOOD", "SHADOW", "SKELETON", "TORNADO", "METEOR", "CANNON",
    "RAFT", "AIM", "LASER", "BOMB", "OIL", "ECHO", "LINK", "WALL",
    "STORM", "ARROW", "FAST", "SWARM", "VOLCANO", "HOT", "ROT"
]


def scrabble_score(word):
    return sum(POINTS[letter] for letter in word)


def lexical_senses(token, wordnet, limit):
    senses = []
    for synset in wordnet.synsets(token):
        forms = {token, wordnet.morphy(token, synset.pos())}
        if not any(lemma.name() in forms and lemma.name().islower() for lemma in synset.lemmas()):
            continue
        senses.append({
            "synset": synset.name(),
            "pos": synset.pos(),
            "definition": " ".join(synset.definition().split()),
        })
        if len(senses) == limit:
            break
    return senses


def make_records(config, wordnet, top_n_list, zipf_frequency):
    records = {}
    selection = config["selection"]

    def add(token, source):
        if not token.isascii() or not ASCII_WORD.fullmatch(token.upper()):
            return False
        word = token.upper()
        senses = lexical_senses(token, wordnet, selection["max_definitions"])
        if not senses:
            return False
        records[word] = {
            "word": word,
            "definitions": [sense["definition"] for sense in senses],
            "senses": senses,
            "source": source,
            "zipf": round(float(zipf_frequency(token, "en")), 3),
            "score": scrabble_score(word),
        }
        return True

    for word in CURATED_WORDS:
        if not add(word.lower(), "curated"):
            raise ValueError(f"No ordinary WordNet sense for curated word {word}")
    count = 0
    for token in top_n_list("en", selection["candidate_limit"]):
        if token.upper() not in records and add(token, "frequent"):
            count += 1
            if count == selection["frequency_count"]:
                break
    if count != selection["frequency_count"]:
        raise ValueError(f"Only {count} eligible words. Increase selection.candidate_limit.")
    return list(records.values())


def compatible(effects, delivery, modifier):
    if not 1 <= len(effects) <= 2 or len(set(effects)) != len(effects):
        return False
    if any(effect not in EFFECTS for effect in effects) or delivery not in DELIVERIES:
        return False
    if not modifier:
        return True
    if delivery != "projectile":
        return False
    return (modifier == "pierce"
            or modifier == "critical" and "physical" in effects
            or modifier == "spread" and "poison" in effects)


def validate(catalog):
    if catalog["version"] != 1 or not catalog["words"]:
        raise ValueError("Invalid or empty catalog")
    seen = set()
    for item in catalog["words"]:
        word = item["word"]
        if not ASCII_WORD.fullmatch(word) or word in seen:
            raise ValueError(f"Invalid or duplicate word: {word}")
        seen.add(word)
        if item["score"] != scrabble_score(word) or not 0 <= item["zipf"] <= 8:
            raise ValueError(f"Invalid scores for {word}")
        senses = item["senses"]
        if not senses or not 0 <= item["selected_sense"] < len(senses):
            raise ValueError(f"Missing selected lexical sense for {word}")
        if [sense["definition"] for sense in senses] != item["definitions"]:
            raise ValueError(f"Definitions and senses disagree for {word}")
        if not compatible(item["effects"], item["delivery"], item["modifier"]):
            raise ValueError(f"Incompatible mechanics for {word}")


def classify(records, config, overrides, *, offline=False):
    import torch
    from sentence_transformers import SentenceTransformer

    torch.set_num_threads(config["model"]["cpu_threads"])
    model_config = config["model"]
    model = SentenceTransformer(model_config["id"], revision=model_config["revision"],
                                device="cpu", local_files_only=offline)
    prototypes = dict(config["prototypes"])
    labels = [label for label, prompts in prototypes.items() for _ in prompts]
    vectors = model.encode([prompt for prompts in prototypes.values() for prompt in prompts],
                           normalize_embeddings=True, convert_to_numpy=True)
    texts = [f"{record['word']}: {definition}"
             for record in records for definition in record["definitions"]]
    embeddings = model.encode(texts, batch_size=64, normalize_embeddings=True, convert_to_numpy=True)
    thresholds = config["selection"]["thresholds"]
    traces = {}
    offset = 0
    for record in records:
        count = len(record["senses"])
        similarities = embeddings[offset:offset + count] @ vectors.T
        offset += count
        peaks = similarities.max(axis=0)
        column_by_label = {
            label: max((i for i, entry in enumerate(labels) if entry == label), key=peaks.__getitem__)
            for label in prototypes
        }
        scores = {label: float(peaks[index]) for label, index in column_by_label.items()}
        effects, delivery, modifier, decisions = select_mechanics(scores, thresholds)
        classifier_result = {"effects": effects, "delivery": delivery, "modifier": modifier}
        override = overrides.get(record["word"], {})
        record.update(classifier_result | override)
        best_label = effects[0] if decisions["effect"] != "fallback" else delivery
        if best_label == "projectile" and decisions["effect"] == "fallback":
            best_label = modifier
        record["selected_sense"] = int(similarities[:, column_by_label[best_label]].argmax()) if best_label else 0
        traces[record["word"]] = {
            "similarities": {
                dimension: {name: round(scores[name], 5) for name in names}
                for dimension, names in (("effects", EFFECTS), ("deliveries", DELIVERIES),
                                         ("modifiers", MODIFIERS), ("ordinary", ("baseline",)))
            },
            "decisions": decisions,
            "classified": classifier_result,
            "override": override or None,
        }
    return traces


def select_mechanics(scores, thresholds):
    qualified = sorted(
        (effect for effect in EFFECTS
         if scores[effect] >= thresholds["effect"]
         and scores[effect] - scores["baseline"] >= thresholds["effect_margin"]),
        key=lambda label: (-scores[label], label),
    )
    effects = qualified[:1] or DEFAULT[0].copy()
    for label in qualified[1:]:
        if (scores[label] >= thresholds["secondary_effect"]
                and scores[label] - scores["baseline"] >= thresholds["secondary_effect_margin"]):
            effects.append(label)
            break

    def confident(labels, dimension):
        winner, runner_up, *_ = sorted(labels, key=lambda label: (-scores[label], label))
        if (scores[winner] >= thresholds[dimension]
                and scores[winner] - scores[runner_up] >= thresholds[f"{dimension}_margin"]):
            return winner
        return ""

    chosen_delivery = confident(DELIVERIES, "delivery")
    delivery = chosen_delivery or DEFAULT[1]
    modifier = confident(MODIFIERS, "modifier")
    decisions = {
        "effect": "selected" if qualified else "fallback",
        "delivery": "selected" if chosen_delivery else "fallback",
        "modifier": "selected" if modifier else "fallback",
    }
    if not compatible(effects, delivery, modifier):
        decisions["modifier"] = f"rejected incompatible {modifier}"
        modifier = ""
    return effects, delivery, modifier, decisions


def summary(records, traces, config):
    ordinary = [record["word"] for record in records
                if (record["effects"], record["delivery"], record["modifier"]) == DEFAULT]
    labels = {"effects": EFFECTS, "delivery": DELIVERIES, "modifier": ("", *MODIFIERS)}
    representative = {}
    for field, options in labels.items():
        representative[field] = {}
        for option in options:
            matches = [record["word"] for record in records
                       if (option in record[field] if field == "effects" else option == record[field])]
            preferred = [word for word in CURATED_WORDS if word in matches]
            representative[field][option or "none"] = {
                "count": len(matches),
                "examples": list(dict.fromkeys(preferred + matches))[:8],
            }
    source_counts = Counter(record["source"] for record in records)
    return {
        "count": len(records),
        "sources": dict(sorted(source_counts.items())),
        "model": {key: config["model"][key] for key in ("id", "revision", "device")},
        "ordinary_towers": {"count": len(ordinary), "rate": round(len(ordinary) / len(records), 4),
                            "examples": ordinary[:20]},
        "effects_deliveries_modifiers": representative,
        "overrides": [word for word, trace in traces.items() if trace["override"]],
    }


def dump(data):
    return json.dumps(data, ensure_ascii=False, indent=2) + "\n"


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--config", type=Path, default=CONFIG_PATH)
    parser.add_argument("--output", type=Path, default=OUTPUT_PATH)
    parser.add_argument("--report", type=Path, help="write summary to a JSON file")
    parser.add_argument("--offline", action="store_true", help="load the pinned model only from cache")
    action = parser.add_mutually_exclusive_group()
    action.add_argument("--check", action="store_true", help="validate the catalog without model inference")
    action.add_argument("--inspect", metavar="WORD", help="explain a word in the existing catalog")
    args = parser.parse_args()

    config = json.loads(args.config.read_text(encoding="utf-8"))
    overrides = json.loads(OVERRIDES_PATH.read_text(encoding="utf-8"))
    if args.check or args.inspect:
        catalog = json.loads(args.output.read_text(encoding="utf-8"))
        validate(catalog)
        if args.check:
            print(f"Validated {len(catalog['words'])} catalog entries.")
            return
        word = args.inspect.strip().upper()
        record = next((row for row in catalog["words"] if row["word"] == word), None)
        if record is None:
            raise ValueError(f"Word absent from catalog: {word}")
        generated = record.copy()
        trace = classify([generated], config, overrides, offline=args.offline)[word]
        print(dump({"definition": record, "selected_sense": record["senses"][record["selected_sense"]],
                    "reclassified": generated, **trace}), end="")
        return

    from nltk.corpus import wordnet
    from wordfreq import top_n_list, zipf_frequency

    if wordnet.get_version() != config["sources"]["wordnet_version"]:
        raise ValueError("The installed WordNet version does not match the configured version")
    records = make_records(config, wordnet, top_n_list, zipf_frequency)
    if not overrides.keys() <= {record["word"] for record in records}:
        raise ValueError("At least one override names a word outside the vocabulary")
    traces = classify(records, config, overrides, offline=args.offline)
    records.sort(key=lambda item: item["word"])
    catalog = {"version": 1, "words": records}
    validate(catalog)
    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_text(dump(catalog), encoding="utf-8")
    report = summary(records, traces, config)
    if args.report:
        args.report.write_text(dump(report), encoding="utf-8")
    print(dump(report), end="")


if __name__ == "__main__":
    try:
        main()
    except (ValueError, OSError, LookupError) as error:
        sys.exit(str(error))
