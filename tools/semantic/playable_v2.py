"""Bounded, dictionary-wide evaluation on fixed snapshots from Godot rack draws."""

from collections import Counter
import json
from math import isclose

from catalog_v2 import WORD, affine


# GameSession 4.7.1 with the shipped V1 catalog. Freeze these snapshots so
# classifier coverage and the specialist offer cannot change the denominator.
RACKS = {
    "opening-42": "FIRESTONEI",
    "retained-42": "STONEIORTI",  # Place FIRE at (3, 1), then refill.
    "exchange-19": "GROUPSICIU",
    "exchange-73": "SMOOTHIAEE",
    "expanded-73": "SMOOTHIAEESA",  # After exchange, buy two extra slots.
}


def playable_choices(dictionary_path, racks=RACKS):
    """Enumerate all legal choices, including spellings absent from the catalog."""
    capacities = {label: Counter(rack) for label, rack in racks.items()}
    choices = {label: [] for label in racks}
    for word in sorted(set(dictionary_path.read_text(encoding="utf-8").splitlines())):
        if not WORD.fullmatch(word):
            continue
        letters = Counter(word)
        for label, capacity in capacities.items():
            if letters <= capacity:
                choices[label].append(word)
    return {label: tuple(words) for label, words in choices.items()}


def behavior_signature(behavior):
    """Describe a mechanic without counting different numerical strengths as new ones."""
    return (behavior["trigger"], behavior["targeting"], behavior.get("delivery"),
            tuple(behavior["effects"]), behavior.get("pierce", False),
            behavior.get("condition", "always"), tuple(sorted(behavior.get("parameters", {}))),
            behavior_signature(behavior["on_hit"]) if "on_hit" in behavior else None)


def role_signatures(row):
    """Return effective role signatures, or None for a generic gameplay role.

    Specialization measures departures from standard mechanics. It does not
    measure power level or how often a conditional contribution can trigger.
    """
    tower, upgrade = row["tower"], row["upgrade"]
    tower_signature = None
    upgrade_signature = None
    if tower != "generic":
        signatures = tuple(behavior_signature(behavior) for behavior in tower)
        if len(tower) != 1 or not is_standard_projectile(tower[0], row["score"]):
            tower_signature = signatures
    if upgrade != "generic":
        # Power-only upgrades are the generic contribution, irrespective of size.
        mechanics = (tuple(sorted(upgrade.get("modifiers", {}))), upgrade.get("pierce", False),
                     tuple(effect["effect"] for effect in upgrade.get("effects", ())),
                     tuple(behavior_signature(behavior) for behavior in upgrade.get("behaviors", ())))
        if any(mechanics):
            upgrade_signature = mechanics
    return {"tower": tower_signature, "upgrade": upgrade_signature}


def is_standard_projectile(behavior, score):
    if (behavior["trigger"] != "periodic" or behavior["targeting"] != "nearest_enemy"
            or behavior.get("delivery") != "projectile" or behavior["effects"] != ["physical"]
            or behavior.get("pierce") or "on_hit" in behavior):
        return False
    # Match the unspecialized projectile in TowerConfiguration._attack_parameters.
    defaults = {"damage": 2.3 + 0.84 * score, "interval": 0.95,
                "reach": 3.0 + min(0.65, score * 0.032), "critical": 0.0}
    return all(isclose(affine(value, score, f"parameters.{name}"), defaults[name],
                       rel_tol=1e-9, abs_tol=1e-9)
               for name, value in behavior.get("parameters", {}).items())


def playable_metrics(choices, catalog, excluded, legacy_catalog_path=None):
    """Summarize unique build choices and per-rack opportunities."""
    legacy = None
    if legacy_catalog_path is not None:
        legacy_catalog = json.loads(legacy_catalog_path.read_text(encoding="utf-8"))
        if legacy_catalog.get("version", 1) == 1:
            legacy = {row["word"] for row in legacy_catalog["words"]}
    by_word = {row["word"]: row for row in catalog["words"]}
    all_words = sorted({word for rack in choices.values() for word in rack})
    missing = set(all_words) - by_word.keys()
    if not missing <= excluded.keys():
        raise ValueError("Missing vocabulary exclusion reason for playable words")
    if excluded.keys() & by_word.keys():
        raise ValueError("Vocabulary exclusions overlap classified words")
    signatures = {word: role_signatures(by_word[word]) for word in all_words if word in by_word}

    def partition(words):
        count = len(words)
        covered = [word for word in words if word in signatures]
        roles = {}
        for role in ("tower", "upgrade"):
            specialized = {word: signatures[word][role] for word in covered
                           if signatures[word][role] is not None}
            abstained = sum(by_word[word][role] == "generic" for word in covered)
            roles[role] = dict(
                effective_specialized=len(specialized),
                effective_rate=round(len(specialized) / count, 4) if count else None,
                effective_rate_among_classified=round(len(specialized) / len(covered), 4)
                if covered else None,
                classifier_abstained=abstained,
                mechanically_generic=len(covered) - abstained - len(specialized),
                signatures=len(set(specialized.values())),
            )
        result = dict(words=count, classified=len(covered),
                      vocabulary_excluded=dict(sorted(Counter(excluded[word] for word in words
                                                              if word in missing).items())),
                      roles=roles)
        if legacy is not None:
            result["dictionary_only_legacy"] = count - len(legacy.intersection(words))
        return result

    result = dict(unique=partition(all_words),
                  lengths={label: partition([word for word in all_words if select(len(word))])
                           for label, select in (("3", lambda n: n == 3), ("4", lambda n: n == 4),
                                                 ("5+", lambda n: n >= 5))},
                  racks={label: dict(letters=RACKS.get(label), **partition(words))
                         for label, words in choices.items()})
    if legacy is not None:
        result["source"] = {
            "legacy_catalog": partition([word for word in all_words if word in legacy]),
            "dictionary_only": partition([word for word in all_words if word not in legacy]),
        }
    return result
