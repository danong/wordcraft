class_name MechanicPresentation
extends RefCounted

static func behavior_title(resolved: ResolvedBehavior) -> String:
	var behavior := resolved.behavior
	var effect := behavior_effect(behavior)
	if effect == "coins":
		return "Nearby death income" if behavior.targeting == GameplayBehavior.Targeting.NEARBY_DEATH else "Income"
	var names := {"physical": "Physical", "burn": "Burning", "poison": "Poison", "lightning": "Lightning", "damage_boost": "Damage", "attack_rate": "Attack rate", "range_boost": "Range", "behavior_rate": "Tempo"}
	var name: String = names.get(effect, effect.capitalize())
	if not behavior.delivery.is_empty():
		return name + " " + behavior.delivery
	match behavior.targeting:
		GameplayBehavior.Targeting.NEARBY_ALLIES: return name + " support"
		GameplayBehavior.Targeting.IMPACT_AREA: return name + " splash"
		GameplayBehavior.Targeting.HIT_TARGET: return name + " on hit"
		GameplayBehavior.Targeting.NEARBY_ENEMIES: return name + " spread on hit"
	return name

# Rows use effect or parameter identifiers and carry their display captions separately.
static func rows(resolved: ResolvedBehavior) -> Dictionary:
	var rows := {}
	var behavior := resolved.behavior
	var p := resolved.parameters
	var effects := behavior.effects
	if effects.has("physical"):
		rows["physical"] = ["%.1f" % p.damage, [p.damage], "physical", "Damage"]
	if resolved.control_impact:
		var damage := EffectResolution.control_impact_damage(p.damage)
		var caption := "Control impact" if effects.has("physical") else "Damage"
		rows["control_impact"] = ["%.1f" % damage, [damage], "physical", caption]
	for effect: String in effects:
		if effect == "physical":
			continue
		var s := resolved.parameters_for(effect)
		var caption := effect.capitalize()
		var value := ""
		var numbers: Array = []
		match effect:
			"burn", "poison", "bleed":
				var rate: float = s.intensity * (EffectResolution.BURN_RATE_FACTOR if effect == "burn" else (EffectResolution.BLEED_RATE_FACTOR if effect == "bleed" else 1.0))
				caption = effect.capitalize()
				value = "%.1f/s × %.1fs" % [rate, s.duration]
				numbers = [rate, s.duration]
			"lightning":
				caption = "Lightning"
				value = "%.1f" % s.damage
				numbers = [s.damage]
			"coins":
				caption = "Coins"
				var timing := ""
				match behavior.trigger:
					GameplayBehavior.Trigger.ON_ATTACK: timing = "/attack"
					GameplayBehavior.Trigger.ON_KILL: timing = "/death" if behavior.targeting == GameplayBehavior.Targeting.NEARBY_DEATH else "/kill"
					GameplayBehavior.Trigger.ON_WAVE_CLEAR: timing = "/wave"
				value = "%s%s" % [String.num(s.coin_amount, 2), timing]
				numbers = [s.coin_amount]
			"damage_boost", "attack_rate", "range_boost", "behavior_rate":
				caption = support_capability(effect).capitalize()
				value = "+%.0f%%" % (s.intensity * 100.0)
				numbers = [s.intensity]
			"slow", "chill":
				var duration: float = s.duration * (EffectResolution.SLOW_DURATION_FACTOR if effect == "slow" else 1.0)
				value = "%.0f%% × %.1fs" % [EnemyStatus.SLOW_SPEED_PENALTY * 100.0, duration]
				numbers = [EnemyStatus.SLOW_SPEED_PENALTY, duration]
			"volatile":
				value = "%.1f × %.1fs" % [s.intensity * EffectResolution.VOLATILE_DAMAGE_FACTOR, s.duration]
				numbers = [s.intensity * EffectResolution.VOLATILE_DAMAGE_FACTOR, s.duration]
			"knockback":
				value = "%.1f cells" % EffectResolution.knockback_distance(p.damage * resolved.displacement_damage_scale)
				numbers = [EffectResolution.knockback_distance(p.damage * resolved.displacement_damage_scale)]
			"pull":
				value = "%.1f cells" % EffectResolution.PULL_DISTANCE
				numbers = [EffectResolution.PULL_DISTANCE]
			"rewind":
				value = "%.1fs" % EffectResolution.REWIND_SECONDS
				numbers = [EffectResolution.REWIND_SECONDS]
			_:
				var duration: float = s.duration
				if effect == "slow": duration *= EffectResolution.SLOW_DURATION_FACTOR
				if effect == "stun": duration = EffectResolution.stun_duration(duration)
				if effect == "root": duration = minf(duration, EffectResolution.ROOT_DURATION_LIMIT)
				value = "%.1fs" % duration
				numbers = [duration]
		rows[effect] = [value, numbers, effect, caption]
	if not behavior.delivery.is_empty():
		rows["range"] = ["%.1f" % p.reach, [p.reach], "", "Range"]
	if p.radius > 0.0:
		rows["radius"] = ["%.1f" % p.radius, [p.radius], "", radius_label(behavior.delivery) if not behavior.delivery.is_empty() else "Radius"]
	if behavior.trigger == GameplayBehavior.Trigger.PERIODIC:
		rows["interval"] = ["%.1fs" % p.interval, [p.interval], "", "Interval"]
	if p.critical > 0.0 and effects.has("physical"):
		rows["critical"] = ["%.0f%%" % (p.critical * 100.0), [p.critical], "", "Critical"]
	if resolved.piercing:
		rows["pierce"] = ["+2 targets", [2.0], "", "Pierce"]
	return rows

static func stat_description(resolved: ResolvedBehavior, id: String, effect: String) -> String:
	var behavior := resolved.behavior
	var parameters := resolved.parameters
	match id:
		"range":
			return "Hits enemies within %.2f cells of the tower." % parameters.reach if behavior.delivery == "aura" \
				else "Targets enemies within %.2f cells of the tower." % parameters.reach
		"radius":
			match behavior.delivery:
				"chain": return "Each jump can reach %.2f cells from its previous target." % parameters.radius
				"pulse", "field": return "Affects enemies within %.2f cells of the impact point." % parameters.radius
			match behavior.targeting:
				GameplayBehavior.Targeting.NEARBY_ALLIES: return "Supports other towers within %.2f cells." % parameters.radius
				GameplayBehavior.Targeting.NEARBY_DEATH: return "Pays for deaths within %.2f cells of the tower." % parameters.radius
				GameplayBehavior.Targeting.IMPACT_AREA: return "Affects enemies within %.2f cells of the primary hit." % parameters.radius
			return "Area extends %.2f cells from its center." % parameters.radius
		"interval":
			return "%.2f seconds between periodic activations during combat." % parameters.interval
		"critical":
			return "%.1f%% chance per attack to multiply physical impact by %.2f. Bonuses add directly to this chance." % [
				parameters.critical * 100.0, BehaviorExecution.CRITICAL_FACTOR]
		"pierce":
			return "The projectile can hit up to two additional enemies behind its target."
	if effect == "coins" or not support_capability(effect).is_empty():
		return utility_description(resolved, effect)
	return effect_description(effect, resolved.parameters_for(effect),
		parameters.damage * resolved.displacement_damage_scale)

static func utility_description(resolved: ResolvedBehavior, effect: String) -> String:
	var stats := resolved.parameters_for(effect)
	var behavior := resolved.behavior
	if effect == "coins":
		var timing := ""
		match behavior.trigger:
			GameplayBehavior.Trigger.PERIODIC:
				timing = "every %.2f s during combat" % stats.interval
			GameplayBehavior.Trigger.ON_ATTACK:
				timing = "per attack"
			GameplayBehavior.Trigger.ON_KILL:
				if behavior.targeting == GameplayBehavior.Targeting.NEARBY_DEATH:
					timing = "per enemy death within %.1f cells" % stats.radius
				else:
					timing = "per credited kill"
			GameplayBehavior.Trigger.ON_WAVE_CLEAR:
				timing = "per cleared wave"
		return "+%s coins %s." % [String.num(stats.coin_amount, 2), timing]
	var capability := support_capability(effect)
	if not capability.is_empty():
		return "Nearby towers gain +%s%% %s within %.1f cells." % [String.num(stats.intensity * 100.0, 1), capability, stats.radius]
	return effect_description(effect, stats)

static func support_capability(effect: String) -> String:
	match effect:
		"attack_rate": return "attack frequency"
		"damage_boost": return "damage"
		"range_boost": return "attack range"
		"behavior_rate": return "periodic behavior frequency"
	return ""

static func radius_label(delivery: String) -> String:
	return "Jump range" if delivery == "chain" else "Area radius"

static func delivery_description(delivery: String) -> String:
	match delivery:
		"aura": return "Hits every enemy within tower range."
		"beam": return "Hits enemies along a line through the target."
		"pulse": return "Hits enemies around the target."
		"field": return "Leaves a field at the target for %d pulses, %.2f s apart." % [Combat.FIELD_PULSES, Combat.FIELD_INTERVAL]
		"chain": return "Jumps to up to two more enemies, hitting each enemy once."
		"swarm": return "Attacks the three nearest enemies in range."
	return ""

static func effect_description(effect: String, stats: BehaviorParameters, displacement_damage: float = NAN) -> String:
	var duration: float = stats.duration
	var intensity: float = stats.intensity
	match effect:
		"physical": return "Armor reduces physical impact."
		"lightning": return "Lightning · %.1f damage." % stats.damage
		"poison": return "Poison · %.1f/s for %.1f s. Stacks up to %d times." % [intensity, duration, EnemyStatus.POISON_LIMIT]
		"burn": return "Burn · %.1f/s for %.1f s." % [intensity * EffectResolution.BURN_RATE_FACTOR, duration]
		"bleed": return "Bleed · %.1f/s for %.1f s. Keeps the strongest rate." % [intensity * EffectResolution.BLEED_RATE_FACTOR, duration]
		"slow": return "Slow · %.0f%% less speed for %.1f s." % [EnemyStatus.SLOW_SPEED_PENALTY * 100.0, duration * EffectResolution.SLOW_DURATION_FACTOR]
		"chill": return "Chill · %.0f%% less speed for %.1f s. A second chill freezes for %.2f s." % [EnemyStatus.SLOW_SPEED_PENALTY * 100.0, duration, EnemyStatus.freeze_duration(duration)]
		"stun": return "Stun · Stops movement for %.2f s." % EffectResolution.stun_duration(duration)
		"wet": return "Wet · Soaks enemies for %.1f s." % duration
		"oil": return "Oil · Coats enemies for %.1f s." % duration
		"vulnerability": return "Vulnerability · Takes %.0f%% more damage for %.1f s." % [EnemyStatus.VULNERABILITY_BONUS * 100.0, duration]
		"sunder": return "Sunder · Removes up to %.0f armor for %.1f s." % [EnemyStatus.SUNDER_ARMOR, duration]
		"root": return "Root · Stops movement for %.2f s." % minf(duration, EffectResolution.ROOT_DURATION_LIMIT)
		"knockback": return "Knockback · Pushes enemies back %.1f cells." % EffectResolution.knockback_distance(displacement_damage)
		"pull": return "Pull · Moves enemies up to %.1f cells along their route toward the attack center." % EffectResolution.PULL_DISTANCE
		"rewind": return "Rewind · Moves enemies back %.2f s at their normal speed." % EffectResolution.REWIND_SECONDS
		"contagion": return "Contagion · Marks enemies for %.1f s." % duration
		"volatile": return "Volatile · If killed within %.1f s, blasts enemies within %.1f cells for %.1f damage." % [duration, Combat.DEATH_RADIUS, intensity * EffectResolution.VOLATILE_DAMAGE_FACTOR]
	return effect.capitalize()
static func behavior_effect(behavior: GameplayBehavior) -> String:
	for effect: String in behavior.effects:
		if effect != "physical":
			return effect
	return "physical"


static func upgrade_lines(upgrade: UpgradeDefinition) -> PackedStringArray:
	var lines := PackedStringArray()
	if upgrade.power_bonus != 0.0:
		lines.append("Power  %+.1f%%" % (upgrade.power_bonus * 100.0))
	for key: String in upgrade.modifiers:
		var bonus := upgrade.modifiers[key] * 100.0
		match key:
			"interval": lines.append("Activation rate  %+.1f%%" % bonus)
			"critical": lines.append("Critical chance  %+.1f%%" % bonus)
			_: lines.append("%s  %+.1f%%" % [key.capitalize(), bonus])
	if upgrade.piercing:
		lines.append("Projectiles  +2 targets")
	for effect: String in upgrade.effect_factors:
		var factors := upgrade.effect_factors[effect]
		var details := PackedStringArray()
		for parameter: String in ["damage", "duration", "intensity"]:
			var factor: float = factors.get(parameter)
			if not is_nan(factor):
				details.append("%.0f%% of attack %s" % [factor * 100.0, parameter])
		lines.append("Attach %s to attacks%s" % [effect.capitalize(),
			"" if details.is_empty() else "  ·  " + ", ".join(details)])
	for behavior: GameplayBehavior in upgrade.added_behaviors:
		var described := ResolvedBehavior.new()
		described.behavior = behavior
		var title := behavior_title(described)
		var details := PackedStringArray()
		if behavior.trigger == GameplayBehavior.Trigger.ON_HIT:
			lines.append(title + "  ·  on projectile impact")
			for parameter: String in ["damage", "duration", "intensity"]:
				var factor: float = behavior.overrides.get(parameter)
				if not is_nan(factor):
					details.append("%.0f%% of attack %s" % [factor * 100.0, parameter])
			if not is_nan(behavior.overrides.radius):
				details.append("%.2f cell radius" % behavior.overrides.radius)
			if behavior.hit_condition == GameplayBehavior.HitCondition.PRIMARY_ALREADY_POISONED:
				details.append("requires a poisoned target before impact")
		else:
			described.parameters = behavior.overrides
			lines.append(title + "  ·  reinforces a match or activates separately")
			if behavior.effects.has("coins") or behavior.trigger == GameplayBehavior.Trigger.PASSIVE:
				for row: Array in rows(described).values():
					details.append("%s %s" % [row[3], row[0]])
			else:
				for parameter: String in ["damage", "interval", "reach", "radius", "duration", "intensity"]:
					var value: float = behavior.overrides.get(parameter)
					if not is_nan(value):
						details.append("%s %s" % [parameter.capitalize(), String.num(value, 2)])
		if not details.is_empty():
			lines.append("Base contribution  ·  " + ", ".join(details))
	return lines
