"""Sense-local classification and V2 adaptation, with no model dependencies."""
from collections import Counter

from catalog_v2 import AREA_DELIVERIES, DURATION_EFFECTS, INTENSITY_EFFECTS
from playable_v2 import role_signatures


def plausibility_floor(mapping, config, floor, *, secondary=False):
    minimum = max(floor, config.get("secondary_floor", floor)) if secondary else floor
    return minimum + mapping.get("floor_offset", 0)


def interpret(senses, config, floor):
    """Rank supported bundles using only evidence from their own sense."""
    candidates = []
    for sense in senses:
        evidence = sense["evidence"]
        ranked = sorted(evidence, key=lambda name: (-evidence[name]["strength"], name))
        chosen, rejected, groups = [], {}, set()
        for name in ranked:
            mapping = config["capabilities"][name]
            group = mapping["group"]
            if evidence[name]["strength"] < plausibility_floor(mapping, config, floor,
                                                               secondary=bool(chosen)):
                rejected[name] = "below plausibility floor"
            elif group in groups or any(
                name in pair and any(other in pair for other in chosen)
                for pair in config["incompatible"]
            ):
                rejected[name] = "incompatible with stronger capability"
            elif len(chosen) >= config["max_capabilities"]:
                rejected[name] = "capability limit"
            else:
                groups.add(group)
                chosen.append(name)
        candidates.append(dict(sense, capabilities=chosen, rejected=rejected,
                               rank=evidence[chosen[0]]["strength"] if chosen else 0))
    selected = max(range(len(candidates)), key=lambda index: candidates[index]["rank"])
    return selected, candidates


def attack(delivery, effects, **parameters):
    return dict(trigger="periodic", targeting="nearest_enemy", delivery=delivery,
                effects=effects, parameters=parameters)


def utility(mapping, strength, upgrade):
    kind, value = mapping["kind"], mapping["value"]
    prefix = "upgrade_" if upgrade else ""
    if kind == "support":
        return dict(trigger="passive", targeting="nearby_allies", effects=[value],
                    parameters=dict(radius=strength["utility_radius"],
                                    intensity=strength[prefix + "support"]))
    targeting = mapping.get("targeting", "none")
    parameters = {}
    if value == "periodic":
        parameters["interval"] = strength["income_interval"]
    if targeting == "nearby_death":
        parameters["radius"] = strength["utility_radius"]
    parameters["coin_amount"] = strength[prefix + "income"]
    return dict(trigger=value, targeting=targeting, effects=["coins"], parameters=parameters)


def area_parameter(delivery):
    if delivery == "aura":
        return "reach"
    if delivery in AREA_DELIVERIES:
        return "radius"
    return None


def adapt_tower(capabilities, strength):
    behaviors, effects, parameters = [], [], {}
    delivery = "projectile"
    has_attack = area = pierce = False
    for _, mapping in capabilities:
        kind, value = mapping["kind"], mapping["value"]
        has_attack |= kind in ("effect", "delivery", "modifier", "area", "pierce")
        if kind == "effect":
            effects.append(value)
            if value == "contagion":
                effects.append("poison")
            if value == "physical":
                parameters["damage"] = strength["impact_damage"]
        elif kind == "delivery":
            delivery = value
            if parameter := mapping.get("tower_modifier"):
                parameters[parameter] = strength["tower_modifiers"][parameter]
        elif kind == "modifier":
            parameters[value] = strength["tower_modifiers"][value]
        elif kind == "area":
            area = True
        elif kind == "pierce":
            pierce = True
        elif kind in ("support", "coins"):
            behavior = utility(mapping, strength, False)
            behaviors.append(behavior)
            has_attack |= needs_source_attack(behavior)
    if area:
        if delivery == "projectile":
            delivery = "pulse"
        if parameter := area_parameter(delivery):
            parameters[parameter] = strength["tower_modifiers"][parameter]
    if has_attack:
        if "critical" in parameters or not effects:
            effects.insert(0, "physical")
        primary = attack(delivery, list(dict.fromkeys(effects)), **parameters)
        if pierce and delivery == "projectile":
            primary["pierce"] = True
        behaviors.insert(0, primary)
    return behaviors or "generic", [name for name, mapping in capabilities
                                    if mapping["kind"] != "upgrade_modifier"]


def needs_source_attack(behavior):
    return behavior["trigger"] in ("on_attack", "on_kill") and behavior["targeting"] == "none"


def attach_effect(upgrade, effect, strength):
    factors = {}
    if effect in DURATION_EFFECTS:
        factors["duration"] = strength["status_factor"]
    if effect in INTENSITY_EFFECTS:
        factors["intensity"] = strength["status_factor"]
    if effect == "lightning":
        factors["damage"] = strength["impact_factor"]
    upgrade.setdefault("effects", []).append(dict(effect=effect, parameters=factors))


def adapt_upgrade(capabilities, strength):
    upgrade, contributed = {}, []
    delivery = "projectile"
    forms = strength.get("secondary_attack")
    secondary_delivery = secondary_control = None
    area = False
    effects = {mapping["value"] for _, mapping in capabilities if mapping["kind"] == "effect"}
    names = {name for name, _ in capabilities}
    for name, mapping in capabilities:
        kind, value = mapping["kind"], mapping["value"]
        if kind == "effect":
            if value == "physical":
                upgrade.setdefault("modifiers", {})["damage"] = strength["modifier"]
            elif forms is not None and value in ("pull", "knockback", "rewind"):
                secondary_control = value
            else:
                attach_effect(upgrade, value, strength)
                if value == "contagion" and "poison" not in names:
                    attach_effect(upgrade, "poison", strength)
        elif kind == "delivery":
            delivery = value
            if forms is not None and value != "projectile":
                secondary_delivery = value
            elif value in ("field", "pulse"):
                burning = value == "field" and "burn" in effects
                parameters = dict(radius=strength["splash_radius"])
                if burning:
                    parameters.update(duration=strength["status_factor"], intensity=strength["status_factor"])
                else:
                    parameters["damage"] = strength["impact_factor"]
                upgrade.setdefault("behaviors", []).append(dict(
                    trigger="on_hit", targeting="impact_area",
                    effects=["burn" if burning else "physical"], parameters=parameters))
            elif parameter := mapping.get("upgrade_modifier"):
                upgrade.setdefault("modifiers", {})[parameter] = strength["modifier"]
            else:
                continue
        elif kind in ("modifier", "upgrade_modifier"):
            upgrade.setdefault("modifiers", {})[value] = strength["modifier"]
        elif kind == "area":
            area = True
        elif kind == "pierce":
            upgrade["pierce"] = True
        elif kind in ("support", "coins"):
            upgrade.setdefault("behaviors", []).append(utility(mapping, strength, True))
        else:
            raise ValueError(f"Unknown V2 capability mapping: {kind}")
        contributed.append(name)
    if area and (parameter := area_parameter("pulse" if delivery == "projectile" else delivery)):
        upgrade.setdefault("modifiers", {})[parameter] = strength["modifier"]
    if secondary_delivery:
        parameters = dict(interval=forms["interval"])
        effect = "physical"
        if secondary_delivery == "field" and "burn" in effects:
            effect = "burn"
            parameters.update(duration=forms["duration"], intensity=forms["intensity"])
        else:
            parameters["damage"] = forms["field_damage" if secondary_delivery == "field" else "damage"]
        upgrade.setdefault("behaviors", []).append(attack(secondary_delivery, [effect], **parameters))
    if secondary_control:
        upgrade.setdefault("behaviors", []).append(
            attack("projectile", [secondary_control], interval=forms["interval"], damage=forms["damage"]))
    if "contextual_power" in strength and (upgrade.keys() & {"modifiers", "effects", "pierce"}
            or any(needs_source_attack(behavior) for behavior in upgrade.get("behaviors", []))):
        upgrade["power"] = strength["contextual_power"]
    return upgrade or "generic", contributed


def adapt(names, config):
    capabilities = [(name, config["capabilities"][name]) for name in names]
    tower, tower_names = adapt_tower(capabilities, config["strength"])
    upgrade, upgrade_names = adapt_upgrade(capabilities, config["strength"])
    return tower, upgrade, {
        "tower": tower_names,
        "upgrade": upgrade_names,
        "fallback": {role: "no applicable capability" for role, contributions in
                     (("tower", tower_names), ("upgrade", upgrade_names)) if not contributions},
    }


def classify(records, config, floor):
    rows, traces = [], {}
    for record in sorted(records, key=lambda item: item["word"]):
        selected, candidates = interpret(record["senses"], config, floor)
        names = candidates[selected]["capabilities"]
        tower, upgrade, alignment = adapt(names, config)
        row = {name: record[name] for name in ("word", "score", "zipf")}
        row.update(definitions=[sense["definition"] for sense in candidates],
                   selected_sense=selected, tower=tower, upgrade=upgrade)
        rows.append(row)
        traces[row["word"]] = dict(candidates=candidates, selected_sense=selected,
                                   capabilities=names, **alignment)
    return dict(version=2, fallback_power=config["strength"]["fallback_power"], words=rows), traces


def metrics(catalog, traces):
    rows = catalog["words"]
    counts = Counter(name for trace in traces.values() for name in trace["capabilities"])
    selected = [trace["candidates"][trace["selected_sense"]]["evidence"][name]
                for trace in traces.values() for name in trace["capabilities"]]
    signatures = [role_signatures(row) for row in rows]
    dual = [trace for trace in traces.values() if trace["tower"] and trace["upgrade"]]
    return dict(words=len(rows), roles={
        role: dict(fallback_rate=sum(row[role] == "generic" for row in rows) / len(rows),
                   specialization_rate=sum(row[role] != "generic" for row in rows) / len(rows),
                   effective_rate=sum(bool(item[role]) for item in signatures) / len(rows),
                   signatures=len({item[role] for item in signatures if item[role]}))
        for role in ("tower", "upgrade")
    }, capabilities=dict(sorted(counts.items())), capability_diversity=len(counts),
        mean_evidence=round(sum(item["strength"] for item in selected) / len(selected), 4)
        if selected else None,
        mean_similarity=round(sum(item["similarity"] for item in selected) / len(selected), 4)
        if selected else None,
        lexical_hits=sum(item["lexical"] > 0 for item in selected),
        dual_specialized=len(dual), aligned=sum(bool(set(t["tower"]) & set(t["upgrade"])) for t in dual))
