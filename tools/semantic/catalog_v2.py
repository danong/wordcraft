"""Validate authored V2 catalogs without inference dependencies."""

import math
import re

WORD = re.compile(r"[A-Z]{3,}")
DELIVERIES = frozenset(("projectile", "aura", "beam", "pulse", "field", "swarm", "chain"))
AREA_DELIVERIES = frozenset(("pulse", "field", "chain"))
INTENSITY_EFFECTS = frozenset(("poison", "burn", "bleed", "volatile"))
DURATION_EFFECTS = INTENSITY_EFFECTS | frozenset((
    "slow", "stun", "chill", "wet", "oil", "vulnerability", "sunder", "root", "contagion",
))
ATTACK_EFFECTS = DURATION_EFFECTS | frozenset(("physical", "lightning", "pull", "rewind", "knockback"))
SUPPORT_EFFECTS = frozenset(("attack_rate", "damage_boost", "range_boost", "behavior_rate"))
PARAMETERS = frozenset(("damage", "interval", "reach", "radius", "duration", "intensity", "critical", "coin_amount"))


def fail(path, reason):
    raise ValueError(f"V2 {path}: {reason}")


def fields(value, path, *, required=(), optional=()):
    if not isinstance(value, dict):
        fail(path, "expected an object")
    missing = set(required) - value.keys()
    unknown = value.keys() - (set(required) | set(optional))
    if missing or unknown:
        key = sorted(missing or unknown)[0]
        fail(f"{path}.{key}", "required field" if missing else "unsupported field")


def array(value, path, *, nonempty=False):
    if not isinstance(value, list) or (nonempty and not value):
        fail(path, "expected a nonempty array" if nonempty else "expected an array")


def number(value, path):
    try:
        if type(value) in (int, float) and math.isfinite(value):
            return float(value)
    except OverflowError:
        pass
    fail(path, "expected a finite number")


def integer(value, path):
    result = number(value, path)
    if not result.is_integer():
        fail(path, "expected an integer")
    return int(result)


def affine(value, score, path, *, minimum=0, maximum=None, positive=False):
    if isinstance(value, list):
        if len(value) != 2:
            fail(path, "expected [base, per_point]")
        base = number(value[0], f"{path}[0]")
        per_point = number(value[1], f"{path}[1]")
        value = base + per_point * score
    result = number(value, path)
    if result < minimum or (positive and result <= minimum) or (maximum is not None and result > maximum):
        fail(path, "value is outside the supported range")
    return result


def choice(value, valid, path):
    if not isinstance(value, str) or value not in valid:
        fail(path, "unsupported value")


def effect_list(value, path):
    array(value, path, nonempty=True)
    seen = set()
    for item in value:
        choice(item, ATTACK_EFFECTS | SUPPORT_EFFECTS | {"coins"}, path)
        if item in seen:
            fail(path, f"duplicate effect {item}")
        seen.add(item)
    return seen


def parameters(value, score, path, allowed, required=(), *, bonuses=False):
    fields(value, path, required=required, optional=allowed)
    for name, amount in value.items():
        critical = name == "critical" and not bonuses
        affine(amount, score, f"{path}.{name}", positive=not critical, maximum=1 if critical else None)


def validate_behavior(behavior, score, path, *, position):
    fields(behavior, path, required=("trigger", "targeting", "effects"),
           optional=("delivery", "parameters", "pierce", "on_hit", "condition"))
    trigger, targeting = behavior["trigger"], behavior["targeting"]
    effects = effect_list(behavior["effects"], f"{path}.effects")
    allowed = set()
    required = set()
    context_fields = set()

    if trigger == "on_hit" and position in ("upgrade", "on_hit"):
        choice(targeting, {"hit_target", "nearby_enemies", "impact_area"}, f"{path}.targeting")
        if not effects <= ATTACK_EFFECTS - {"knockback", "pull", "rewind"}:
            fail(f"{path}.effects", "unsupported on-hit effect")
        if "physical" in effects and targeting != "impact_area":
            fail(f"{path}.effects", "on-hit physical damage requires impact_area")
        if targeting != "hit_target":
            required.add("radius")
        if effects & {"physical", "lightning"}:
            required.add("damage")
        if effects & DURATION_EFFECTS:
            allowed.add("duration")
        if effects & INTENSITY_EFFECTS:
            allowed.add("intensity")
        context_fields.add("condition")
        if "condition" in behavior:
            choice(behavior["condition"], {"always", "primary_already_poisoned"}, f"{path}.condition")
    elif position == "on_hit":
        fail(f"{path}.trigger", "expected on_hit")
    elif trigger == "periodic" and targeting == "nearest_enemy":
        delivery = behavior.get("delivery")
        choice(delivery, DELIVERIES, f"{path}.delivery")
        if not effects <= ATTACK_EFFECTS:
            fail(f"{path}.effects", "expected combat effects")
        context_fields.add("delivery")
        allowed.update(("interval", "reach"))
        if effects & {"physical", "lightning", "knockback"} or not effects & (INTENSITY_EFFECTS - {"volatile"}):
            allowed.add("damage")
        if delivery in AREA_DELIVERIES:
            allowed.add("radius")
        if effects & DURATION_EFFECTS:
            allowed.add("duration")
        if effects & INTENSITY_EFFECTS:
            allowed.add("intensity")
        if "physical" in effects:
            allowed.add("critical")
        if delivery == "projectile":
            context_fields.update(("pierce", "on_hit"))
            if "pierce" in behavior and type(behavior["pierce"]) is not bool:
                fail(f"{path}.pierce", "expected a boolean")
            if "on_hit" in behavior:
                validate_behavior(behavior["on_hit"], score, f"{path}.on_hit", position="on_hit")
    elif effects == {"coins"}:
        if targeting == "nearby_death" and trigger == "on_kill":
            required.add("radius")
        elif targeting != "none" or trigger not in ("periodic", "on_attack", "on_wave_clear", "on_kill"):
            fail(f"{path}.trigger", "unsupported coin trigger and targeting combination")
        required.add("coin_amount")
        if trigger == "periodic":
            required.add("interval")
    elif trigger == "passive" and targeting == "nearby_allies" and effects <= SUPPORT_EFFECTS:
        required.update(("radius", "intensity"))
    else:
        fail(f"{path}.trigger", "unsupported trigger, targeting, and effect combination")

    unsupported = behavior.keys() - {"trigger", "targeting", "effects", "parameters"} - context_fields
    if unsupported:
        fail(f"{path}.{sorted(unsupported)[0]}", "field does not apply to this behavior")
    parameters(behavior.get("parameters", {}), score, f"{path}.parameters", allowed, required)


def behaviors(value, score, path, *, position):
    array(value, path, nonempty=position == "tower")
    for index, behavior in enumerate(value):
        location = f"{path}[{index}]"
        validate_behavior(behavior, score, location, position=position)
        if behavior in value[:index]:
            fail(location, "duplicate behavior")
    if position == "tower" and not any("delivery" in behavior for behavior in value):
        for index, behavior in enumerate(value):
            if behavior["trigger"] == "on_attack" or (
                behavior["trigger"] == "on_kill" and behavior["targeting"] == "none"
            ):
                fail(f"{path}[{index}].trigger", "requires an attack in the tower profile")


def validate_upgrade(upgrade, score, path):
    fields(upgrade, path, optional=("power", "modifiers", "pierce", "effects", "behaviors"))
    power = affine(upgrade.get("power", 0), score, f"{path}.power")
    modifiers = upgrade.get("modifiers", {})
    parameters(modifiers, score, f"{path}.modifiers", PARAMETERS, bonuses=True)
    pierce = upgrade.get("pierce", False)
    if type(pierce) is not bool:
        fail(f"{path}.pierce", "expected a boolean")
    attachments = upgrade.get("effects", [])
    array(attachments, f"{path}.effects")
    seen = set()
    for index, attachment in enumerate(attachments):
        location = f"{path}.effects[{index}]"
        fields(attachment, location, required=("effect",), optional=("parameters",))
        effect = attachment["effect"]
        choice(effect, ATTACK_EFFECTS, f"{location}.effect")
        if effect in seen:
            fail(f"{location}.effect", "duplicate attached effect")
        seen.add(effect)
        allowed = set()
        if effect == "lightning":
            allowed.add("damage")
        if effect in DURATION_EFFECTS:
            allowed.add("duration")
        if effect in INTENSITY_EFFECTS:
            allowed.add("intensity")
        parameters(attachment.get("parameters", {}), score, f"{location}.parameters", allowed)
    added = upgrade.get("behaviors", [])
    behaviors(added, score, f"{path}.behaviors", position="upgrade")
    if not (power or modifiers or pierce or attachments or added):
        fail(path, "expected a modifier, effect, behavior, pierce, or positive power")


def validate_v2(catalog, scrabble_score):
    fields(catalog, "catalog", required=("version", "fallback_power", "words"))
    if integer(catalog["version"], "version") != 2:
        fail("version", "expected version 2")
    fallback = catalog["fallback_power"]
    affine(fallback, 0, "fallback_power")
    if isinstance(fallback, list):
        affine(fallback[1], 0, "fallback_power[1]")
    words = catalog["words"]
    array(words, "words", nonempty=True)
    seen = set()
    for index, row in enumerate(words):
        path = f"words[{index}]"
        fields(row, path, required=("word", "score", "definitions", "selected_sense", "tower", "upgrade"),
               optional=("zipf",))
        word = row["word"]
        if not isinstance(word, str) or not WORD.fullmatch(word):
            fail(f"{path}.word", "expected uppercase ASCII letters")
        path += f" ({word})"
        if word in seen:
            fail(f"{path}.word", "duplicate word")
        seen.add(word)
        score = integer(row["score"], f"{path}.score")
        if score != scrabble_score(word):
            fail(f"{path}.score", f"expected Scrabble score {scrabble_score(word)}")
        affine(fallback, score, f"{path}.fallback_power")
        definitions = row["definitions"]
        array(definitions, f"{path}.definitions", nonempty=True)
        for definition in definitions:
            if not isinstance(definition, str) or not definition.strip():
                fail(f"{path}.definitions", "expected nonblank strings")
        sense = integer(row["selected_sense"], f"{path}.selected_sense")
        if not 0 <= sense < len(definitions):
            fail(f"{path}.selected_sense", "index outside definitions")
        if "zipf" in row and not 0 <= number(row["zipf"], f"{path}.zipf") <= 8:
            fail(f"{path}.zipf", "expected a rank between 0 and 8")
        if row["tower"] != "generic":
            behaviors(row["tower"], score, f"{path}.tower", position="tower")
        if row["upgrade"] != "generic":
            validate_upgrade(row["upgrade"], score, f"{path}.upgrade")
