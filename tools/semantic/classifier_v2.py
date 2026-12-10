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


def adapt(names, config):
    """Translate a shared capability bundle and track each role's contributions."""
    strength = config["strength"]
    mappings = config["capabilities"]
    tower, upgrade, tower_names, upgrade_names = [], {}, [], []
    delivery, effects, parameters = "projectile", [], {}
    has_attack = False
    pierce = area = False
    secondary_delivery = None
    secondary_control = None
    for name in names:
        mapping = mappings[name]
        kind, value = mapping["kind"], mapping["value"]
        tower_names.append(name)
        upgrade_names.append(name)
        if kind == "effect":
            has_attack = True
            effects.append(value)
            if value == "contagion":
                effects.append("poison")
            if value == "physical":
                parameters["damage"] = strength["impact_damage"]
                upgrade.setdefault("modifiers", {})["damage"] = strength["modifier"]
                continue
            if "secondary_attack" in strength and value in ("pull", "knockback", "rewind"):
                secondary_control = value
                continue
            factors = {}
            if value in DURATION_EFFECTS:
                factors["duration"] = strength["status_factor"]
            if value in INTENSITY_EFFECTS:
                factors["intensity"] = strength["status_factor"]
            if value == "lightning":
                factors["damage"] = strength["impact_factor"]
            attached = upgrade.setdefault("effects", [])
            attached.append(dict(effect=value, parameters=factors))
            if value == "contagion" and "poison" not in names:
                attached.append(dict(effect="poison", parameters=dict(
                    duration=strength["status_factor"], intensity=strength["status_factor"])))
        elif kind == "delivery":
            has_attack = True
            delivery = value
            if mapping.get("tower_modifier"):
                parameter = mapping["tower_modifier"]
                parameters[parameter] = strength["tower_modifiers"][parameter]
            if "secondary_attack" in strength and value != "projectile":
                secondary_delivery = value
            elif value in ("field", "pulse"):
                upgrade.setdefault("behaviors", []).append(dict(
                    trigger="on_hit", targeting="impact_area", effects=["physical"],
                    parameters=dict(radius=strength["splash_radius"], damage=strength["impact_factor"])))
            elif mapping.get("upgrade_modifier"):
                upgrade.setdefault("modifiers", {})[mapping["upgrade_modifier"]] = strength["modifier"]
            else:
                upgrade_names.pop()
        elif kind == "modifier":
            has_attack = True
            parameters[value] = strength["tower_modifiers"][value]
            upgrade.setdefault("modifiers", {})[value] = strength["modifier"]
        elif kind == "area":
            has_attack = area = True
        elif kind == "pierce":
            has_attack = pierce = True
            upgrade["pierce"] = True
        elif kind == "support":
            utility = dict(trigger="passive", targeting="nearby_allies", effects=[value])
            tower.append(dict(utility, parameters=dict(radius=strength["utility_radius"],
                                                       intensity=strength["support"])))
            upgrade.setdefault("behaviors", []).append(dict(
                utility, parameters=dict(radius=strength["utility_radius"],
                                         intensity=strength["upgrade_support"])))
        elif kind == "coins":
            utility = dict(trigger=value, targeting=mapping.get("targeting", "none"), effects=["coins"])
            has_attack |= value == "on_attack" or (value == "on_kill" and utility["targeting"] == "none")
            shared = {}
            if value == "periodic":
                shared["interval"] = strength["income_interval"]
            if utility["targeting"] == "nearby_death":
                shared["radius"] = strength["utility_radius"]
            tower.append(dict(utility, parameters=dict(shared, coin_amount=strength["income"])))
            upgrade.setdefault("behaviors", []).append(dict(
                utility, parameters=dict(shared, coin_amount=strength["upgrade_income"])))
        elif kind == "upgrade_modifier":
            tower_names.pop()
            upgrade.setdefault("modifiers", {})[value] = strength["modifier"]
        else:
            raise ValueError(f"Unknown V2 capability mapping: {kind}")
    if area:
        if delivery == "projectile":
            delivery = "pulse"
        parameter = "reach" if delivery == "aura" else "radius"
        if delivery == "aura" or delivery in AREA_DELIVERIES:
            parameters[parameter] = strength["tower_modifiers"][parameter]
            upgrade.setdefault("modifiers", {})[parameter] = strength["modifier"]
    if secondary_delivery:
        forms = strength["secondary_attack"]
        secondary_parameters = dict(interval=forms["interval"])
        secondary_effect = "physical"
        if secondary_delivery == "field" and "burn" in effects:
            secondary_effect = "burn"
            secondary_parameters.update(duration=forms["duration"], intensity=forms["intensity"])
        else:
            damage_key = "field_damage" if secondary_delivery == "field" else "damage"
            secondary_parameters["damage"] = forms[damage_key]
        upgrade.setdefault("behaviors", []).append(
            attack(secondary_delivery, [secondary_effect], **secondary_parameters))
    if secondary_control:
        forms = strength["secondary_attack"]
        upgrade.setdefault("behaviors", []).append(
            attack("projectile", [secondary_control], interval=forms["interval"], damage=forms["damage"]))
    if has_attack:
        if "critical" in parameters or not effects:
            effects.insert(0, "physical")
        if secondary_delivery is None and delivery == "field" and "burn" in effects:
            secondary = next(behavior for behavior in upgrade["behaviors"]
                             if behavior["trigger"] == "on_hit")
            secondary["effects"] = ["burn"]
            del secondary["parameters"]["damage"]
            secondary["parameters"].update(duration=strength["status_factor"],
                                           intensity=strength["status_factor"])
        primary = attack(delivery, list(dict.fromkeys(effects)), **parameters)
        if pierce and delivery == "projectile":
            primary["pierce"] = True
        tower.insert(0, primary)
    # Contextual contributions can have no suitable behavior on a recipient.
    # Grant a smaller score-scaled boost than the generic upgrade supplies.
    if "contextual_power" in strength and (upgrade.keys() & {"modifiers", "effects", "pierce"}
            or any(b["trigger"] in ("on_attack", "on_kill") and b["targeting"] == "none"
                   for b in upgrade.get("behaviors", []))):
        upgrade["power"] = strength["contextual_power"]
    return tower or "generic", upgrade or "generic", {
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
