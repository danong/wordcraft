#!/usr/bin/env python3
"""Generate and inspect the wordcraft catalog using local CPU embeddings."""

from __future__ import annotations

import argparse
from collections import Counter
import json
from pathlib import Path
import re
import sys


ROOT = Path(__file__).resolve().parents[2]
CONFIG_PATH = Path(__file__).with_name("config.json")
OUTPUT_PATH = ROOT / ".cache" / "semantic-v2" / "words.json"
RANKS_PATH = ROOT / "data" / "word_ranks.json"
DICTIONARY_PATH = ROOT / "data" / "dictionary.txt"
OVERRIDES_PATH = Path(__file__).with_name("overrides.json")
BASELINE_PATH = Path(__file__).with_name("baseline.json")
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


def make_records(config, wordnet, zipf_frequency, semantic_pool, semantic_words, baseline):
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

    legacy_ranked = {word for word, row in baseline.items() if row["source"] != "curated"}
    rank_key = lambda word: (-float(zipf_frequency(word.lower(), "en")), word)
    selected = sorted(legacy_ranked, key=rank_key)[:semantic_words]
    new_candidates = sorted((word for word in semantic_pool - set(CURATED_WORDS) - legacy_ranked
                             if len(word) <= 10), key=rank_key)
    for word in new_candidates:
        if len(selected) >= semantic_words:
            break
        if lexical_senses(word.lower(), wordnet, selection["max_definitions"]):
            selected.append(word)
    if len(selected) < semantic_words:
        raise ValueError(f"Only {len(selected)} eligible ESDB words; requested {semantic_words}.")
    for word in selected:
        source = baseline.get(word, {}).get("source", "esdb")
        if not add(word.lower(), source):
            raise ValueError(f"No ordinary WordNet sense for ESDB word {word}")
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
    if not isinstance(catalog, dict):
        raise ValueError("Expected a catalog object")
    if catalog.get("version") == 2:
        from catalog_v2 import validate_v2
        validate_v2(catalog, scrabble_score)
        return
    if catalog.get("version") != 1 or not isinstance(catalog.get("words"), list) or not catalog["words"]:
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


def dictionary_text(catalog):
    words = sorted(catalog)
    return "".join(f"{word}\n" for word in words)


def validate_dictionary(catalog, path, required_words=()):
    actual = path.read_text(encoding="utf-8")
    words = actual.splitlines()
    if actual != dictionary_text(words):
        raise ValueError("Dictionary must be unique and sorted uppercase words")
    if any(not ASCII_WORD.fullmatch(word) or (catalog["version"] == 1 and len(word) > 14)
           for word in words):
        raise ValueError("Dictionary contains an invalid word")
    missing = ({row["word"] for row in catalog["words"]} | set(required_words)) - set(words)
    if missing:
        raise ValueError(f"Dictionary is missing semantic words: {sorted(missing)[:8]}")
    if catalog["version"] == 2:
        from catalog_v2 import affine
        for word in words:
            affine(catalog["fallback_power"], scrabble_score(word), f"fallback_power ({word})")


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


def summary(records, traces, config, dictionary_size, semantic_words, dictionary_count, asset_bytes):
    ordinary = [record["word"] for record in records
                if (record["effects"], record["delivery"], record["modifier"]) == DEFAULT]
    specialized = len(records) - len(ordinary)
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
        "dictionary_size": dictionary_size,
        "semantic_words": semantic_words,
        "dictionary_count": dictionary_count,
        "sources": dict(sorted(source_counts.items())),
        "model": {key: config["model"][key] for key in ("id", "revision", "device")},
        "ordinary_towers": {"count": len(ordinary), "rate": round(len(ordinary) / len(records), 4),
                            "examples": ordinary[:20]},
        "specialized_towers": {"count": specialized, "rate": round(specialized / len(records), 4)},
        "thresholds": config["selection"]["thresholds"],
        "asset_bytes": asset_bytes,
        "effects_deliveries_modifiers": representative,
        "overrides": [word for word, trace in traces.items() if trace["override"]],
    }


def dump(data):
    return json.dumps(data, ensure_ascii=False, indent=2) + "\n"


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--config", type=Path, default=CONFIG_PATH)
    parser.add_argument("--output", type=Path, default=OUTPUT_PATH)
    parser.add_argument("--dictionary-output", type=Path, default=DICTIONARY_PATH)
    parser.add_argument("--dictionary-size", type=int, choices=(60, 70), default=60,
                        help="ESDB size tier for the runtime dictionary (60 or 70)")
    parser.add_argument("--semantic-words", type=int, default=3500,
                        help="number of Zipf-ranked ESDB semantic entries, plus curated words")
    parser.add_argument("--report", type=Path, help="write summary to a JSON file")
    parser.add_argument("--offline", action="store_true", help="load the pinned model only from cache")
    parser.add_argument("--cached-embeddings-only", action="store_true",
                        help="regenerate production with cached vectors and fail on a cache miss")
    action = parser.add_mutually_exclusive_group()
    action.add_argument("--check-ranks", action="store_true", help="verify the shipped word ranks")
    action.add_argument("--ship-ranks", type=Path, metavar="SOURCE",
                        help="project a validated V2 candidate to the shipped word ranks")
    action.add_argument("--check", action="store_true", help="validate the catalog without model inference")
    action.add_argument("--inspect", metavar="WORD", help="explain a word in the existing catalog")
    action.add_argument("--emit-v2", type=Path, metavar="SOURCE",
                        help="validate authored V2 JSON and serialize it to --output")
    action.add_argument("--production-v2", action="store_true",
                        help="generate and validate a production candidate from the playable dictionary")
    action.add_argument("--generate-v2", type=Path, metavar="WORD_LIST")
    action.add_argument("--inspect-v2", metavar="WORD")
    action.add_argument("--evaluate-v2", type=Path, metavar="EVALUATION_FILE")
    action.add_argument("--sweep-v2", type=Path, metavar="WORD_LIST")
    action.add_argument("--sweep-playable-v2", action="store_true",
                        help="sweep specialization on fixed racks from the shipped game")
    parser.add_argument("--v2-config", type=Path, default=CONFIG_PATH.with_name("config_v2.json"))
    args = parser.parse_args()

    if args.check_ranks or args.ship_ranks is not None:
        if args.ship_ranks is None:
            ranks = json.loads(RANKS_PATH.read_text(encoding="utf-8"))
        else:
            catalog = json.loads(args.ship_ranks.read_text(encoding="utf-8"))
            validate(catalog)
            if catalog["version"] != 2:
                raise ValueError("Word ranks require a V2 catalog candidate")
            ranks = {record["word"]: record["zipf"] for record in catalog["words"]}
        dictionary = set(args.dictionary_output.read_text(encoding="utf-8").splitlines())
        if not isinstance(ranks, dict) or not ranks or not ranks.keys() <= dictionary:
            raise ValueError("Word ranks must be a nonempty subset of the playable dictionary")
        if any(not ASCII_WORD.fullmatch(word) or type(rank) not in (int, float)
               or not 0 <= rank <= 8 for word, rank in ranks.items()):
            raise ValueError("Invalid spelling or frequency in word ranks")
        if args.ship_ranks is not None:
            RANKS_PATH.write_text(json.dumps(ranks, sort_keys=True, separators=(",", ":"),
                                            allow_nan=False) + "\n", encoding="utf-8")
        print(f"Validated {len(ranks)} word ranks.")
        return

    if args.cached_embeddings_only and not args.production_v2:
        parser.error("--cached-embeddings-only requires --production-v2")
    if (args.production_v2 or args.generate_v2 or args.inspect_v2 is not None or args.evaluate_v2
            or args.sweep_v2 or args.sweep_playable_v2):
        from pipeline_v2 import run

        run(args, parser)
        return

    if args.emit_v2 is not None:
        if args.output.resolve() in (OUTPUT_PATH, RANKS_PATH):
            parser.error("--emit-v2 requires an explicit alternate --output")
        catalog = json.loads(args.emit_v2.read_text(encoding="utf-8"))
        if not isinstance(catalog, dict) or catalog.get("version") != 2:
            raise ValueError("--emit-v2 requires a version 2 catalog")
        validate(catalog)
        args.output.parent.mkdir(parents=True, exist_ok=True)
        args.output.write_text(
            json.dumps(catalog, ensure_ascii=False, separators=(",", ":"), allow_nan=False) + "\n",
            encoding="utf-8",
        )
        return
    if args.check or args.inspect:
        catalog = json.loads(args.output.read_text(encoding="utf-8"))
        validate(catalog)
        if args.check:
            baseline_words = (json.loads(BASELINE_PATH.read_text(encoding="utf-8"))["words"]
                              if catalog["version"] == 1 else ())
            validate_dictionary(catalog, args.dictionary_output, baseline_words)
            print(f"Validated {len(catalog['words'])} catalog entries.")
            return
        if catalog["version"] == 2:
            word = args.inspect.strip().upper()
            record = next((row for row in catalog["words"] if row["word"] == word), None)
            if record is None:
                raise ValueError(f"Word absent from catalog: {word}")
            print(dump(record), end="")
            return

    config = json.loads(args.config.read_text(encoding="utf-8"))
    overrides = json.loads(OVERRIDES_PATH.read_text(encoding="utf-8"))
    if args.inspect:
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
    from wordfreq import zipf_frequency
    from esdb import load_words

    if wordnet.get_version() != config["sources"]["wordnet_version"]:
        raise ValueError("The installed WordNet version does not match the configured version")
    if args.semantic_words < 0:
        raise ValueError("--semantic-words cannot be negative")
    baseline = json.loads(BASELINE_PATH.read_text(encoding="utf-8"))["words"]
    semantic_pool = load_words(60, offline=args.offline) | set(baseline)
    dictionary_words = load_words(args.dictionary_size, offline=args.offline) | set(baseline)
    records = make_records(config, wordnet, zipf_frequency, semantic_pool,
                           args.semantic_words, baseline)
    if not overrides.keys() <= {record["word"] for record in records}:
        raise ValueError("At least one override names a word outside the vocabulary")
    traces = classify(records, config, overrides, offline=args.offline)
    for record in records:
        frozen = baseline.get(record["word"])
        if frozen is not None:
            for field in ("effects", "delivery", "modifier", "selected_sense"):
                if field in frozen and field not in overrides.get(record["word"], {}):
                    record[field] = frozen[field]
        record.update(overrides.get(record["word"], {}))
    records.sort(key=lambda item: item["word"])
    catalog = {"version": 1, "words": records}
    validate(catalog)
    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_text(dump(catalog), encoding="utf-8")
    args.dictionary_output.parent.mkdir(parents=True, exist_ok=True)
    args.dictionary_output.write_text(dictionary_text(dictionary_words), encoding="utf-8")
    validate_dictionary(catalog, args.dictionary_output, baseline)
    report = summary(records, traces, config, args.dictionary_size,
                     args.semantic_words, len(dictionary_words),
                     {"words.json": args.output.stat().st_size,
                      "dictionary.txt": args.dictionary_output.stat().st_size})
    if args.report:
        args.report.write_text(dump(report), encoding="utf-8")
    print(dump(report), end="")


if __name__ == "__main__":
    try:
        main()
    except (ValueError, OSError, LookupError) as error:
        sys.exit(str(error))
