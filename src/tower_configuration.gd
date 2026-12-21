class_name TowerConfiguration
extends RefCounted

const TIMED_EFFECTS := ["poison", "burn", "bleed", "volatile", "slow", "stun", "chill",
	"wet", "oil", "vulnerability", "sunder", "root", "contagion"]
const MIN_INTERVAL := 0.12
const TUNING := {
	"projectile": [1.0, 0.95, 3.0, 0.0],
	"aura": [0.56, 0.78, 2.15, 0.0],
	"beam": [0.67, 1.14, 3.6, 0.0],
	"pulse": [0.63, 1.26, 2.8, 1.2],
	"field": [0.28, 2.30, 2.9, 1.25],
	"swarm": [0.43, 0.72, 2.8, 0.0],
	"chain": [0.62, 1.24, 3.0, 1.35],
}

var behaviors: Array[ResolvedBehavior] = []
var influence: ElementalInfluence
var terrain_applied := false
var support_bonuses: Dictionary[String, float] = {}

static func has_projectile_specialization(score: int, behavior: GameplayBehavior) -> bool:
	if behavior.secondary != null:
		return true
	var standard := GameplayBehavior.new()
	standard.delivery = "projectile"
	standard.effects = ["physical"]
	var defaults := _attack_parameters(score, standard, {})
	var actual := _attack_parameters(score, behavior, {})
	return not is_equal_approx(actual.damage, defaults.damage) \
		or not is_equal_approx(actual.interval, defaults.interval) \
		or not is_equal_approx(actual.reach, defaults.reach) \
		or actual.critical > 0.0

static func resolve(definition: TowerDefinition, bonuses: Dictionary,
		upgrades: Array[UpgradeDefinition] = [], terrain := LevelDefinition.Terrain.ORDINARY,
		passives: Dictionary = {}) -> TowerConfiguration:
	if definition.elemental_rules != null:
		return _elemental(definition, bonuses, terrain, passives)
	var ordered: Array[UpgradeDefinition] = []
	for upgrade in upgrades:
		if upgrade != null:
			ordered.append(upgrade.weighted(1.0 + passives.installed, "upgrade") if passives.has("installed") else upgrade)
	for axis: Vector2i in [Vector2i.RIGHT, Vector2i.DOWN]:
		if bonuses.has(axis):
			var enchantment: UpgradeDefinition = bonuses[axis]
			ordered.append(enchantment.weighted(board_strength(passives), "row" if axis == Vector2i.RIGHT else "column"))
	ordered.sort_custom(func(a: UpgradeDefinition, b: UpgradeDefinition) -> bool:
		return a.composition_key() < b.composition_key())
	var modifiers: Dictionary[String, float] = {}
	for key: String in passives:
		modifiers[key] = passives[key]
	var power := 1.0 + (upgrades.size() - upgrades.count(null)) * float(passives.get("slot_power", 0.0))
	var length := definition.entry.word.length()
	if length == 3:
		power += float(passives.get("short", 0.0))
	elif length >= 6:
		power += float(passives.get("long", 0.0))
	var piercing := false
	for upgrade in ordered:
		power += upgrade.power_bonus
		piercing = piercing or upgrade.piercing
		for parameter: String in upgrade.modifiers:
			modifiers[parameter] = modifiers.get(parameter, 0.0) + upgrade.modifiers[parameter]

	var configuration := TowerConfiguration.new()
	for index in definition.behaviors.size():
		configuration.behaviors.append(_resolve_spec(definition.behaviors[index], definition.entry.score,
			bonuses, modifiers, power, piercing, "base:%d" % index))
	for upgrade in ordered:
		for index in upgrade.added_behaviors.size():
			var behavior := upgrade.added_behaviors[index]
			if behavior.trigger == GameplayBehavior.Trigger.ON_HIT:
				continue
			var candidate := _resolve_spec(behavior, upgrade.score, bonuses, modifiers, power,
				piercing, "%s:%s:%d" % [upgrade.source, upgrade.word, index])
			_scale(candidate.parameters, behavior.effects, upgrade.weight)
			if not _reinforce(configuration.behaviors, candidate):
				configuration.behaviors.append(candidate)

	# Attachments use the composed recipient's parameters. Terrain and support act on the result.
	var area: float = 1.0 + modifiers.get("radius", 0.0)
	for resolved in configuration.behaviors:
		var behavior := resolved.specification
		if TUNING.has(behavior.delivery):
			_attach_effects(resolved, ordered)
		if behavior.secondary != null:
			_attach_secondary(resolved, behavior.secondary, area, "intrinsic")
		if behavior.delivery == "projectile":
			for upgrade in ordered:
				for index in upgrade.added_behaviors.size():
					var attachment := upgrade.added_behaviors[index]
					if attachment.trigger == GameplayBehavior.Trigger.ON_HIT:
						_attach_secondary(resolved, attachment, area, "%s:%s:%d" % [upgrade.source, upgrade.word, index], upgrade.weight)
		if terrain in LevelDefinition.ENHANCEMENTS and _apply_terrain(resolved, terrain):
			configuration.terrain_applied = true
	return configuration

static func board_strength(passives: Dictionary) -> float:
	return 0.25 * (1.0 + float(passives.get("board", 0.0)))

# Scale payload once, retaining cadence, geometry and binary capabilities.
static func _scale(stats: BehaviorParameters, effects: Array[String], weight: float) -> void:
	stats.damage *= weight
	stats.intensity *= weight
	stats.coin_amount *= weight
	if not effects.any(_uses_intensity):
		stats.duration *= weight

static func _resolve_spec(behavior: GameplayBehavior, score: int, bonuses: Dictionary,
		modifiers: Dictionary[String, float], power: float, piercing: bool, identity: String) -> ResolvedBehavior:
	var resolved := ResolvedBehavior.new()
	resolved.behavior = behavior
	resolved.specification = behavior
	resolved.semantic_id = identity
	resolved.sources = [identity]
	resolved.piercing = behavior.delivery == "projectile" and (behavior.piercing or piercing)
	var area: float = 1.0 + modifiers.get("radius", 0.0)
	var rate: float = 1.0 + modifiers.get("interval", 0.0)
	if TUNING.has(behavior.delivery):
		resolved.control_impact = _has_only_control_effects(behavior.effects)
		var stats := _attack_parameters(score, behavior, bonuses)
		resolved.parameters = stats
		stats.damage *= power * (1.0 + modifiers.get("damage", 0.0))
		stats.intensity *= power * (1.0 + modifiers.get("intensity", 0.0))
		stats.duration *= 1.0 + modifiers.get("duration", 0.0)
		stats.interval = maxf(MIN_INTERVAL, stats.interval / rate)
		stats.reach *= 1.0 + modifiers.get("reach", 0.0)
		if behavior.delivery in ["pulse", "field", "chain"]:
			stats.radius *= area
		if behavior.effects.has("physical"):
			stats.critical = clampf(stats.critical + modifiers.get("critical", 0.0), 0.0, 1.0)
	else:
		resolved.parameters = _utility_parameters(behavior, power, rate, area)
		resolved.parameters.coin_amount *= 1.0 + modifiers.get("coin_amount", 0.0)
		resolved.parameters.intensity *= 1.0 + modifiers.get("intensity", 0.0)
	return resolved

static func _reinforce(recipients: Array[ResolvedBehavior], added: ResolvedBehavior) -> bool:
	var behavior := added.specification
	# Fields place separate persistent objects. Fixed-distance displacement retains its own activation.
	if behavior.delivery == "field" or "pull" in behavior.effects or "rewind" in behavior.effects:
		return false
	for recipient in recipients:
		var base := recipient.specification
		var stats := recipient.parameters
		var extra := added.parameters
		if base.trigger != behavior.trigger or base.targeting != behavior.targeting \
				or base.hit_condition != behavior.hit_condition or base.delivery != behavior.delivery \
				or base.effects != behavior.effects or recipient.piercing != added.piercing \
				or not _same_footprint(stats, extra):
			continue
		if base.secondary != behavior.secondary and (
				base.secondary == null or behavior.secondary == null
				or base.secondary.signature() != behavior.secondary.signature()):
			continue
		# Retain the recipient's cadence and critical roll. Strength is per activation.
		if not is_nan(stats.damage):
			stats.damage += extra.damage
		if not is_nan(stats.duration):
			for effect: String in behavior.effects:
				if effect in TIMED_EFFECTS and not _uses_intensity(effect):
					var duration := recipient.parameters_for(effect).duration
					var reinforced := stats.copy()
					reinforced.duration = duration + extra.duration
					recipient.effect_parameters[effect] = reinforced
			# Damage-over-time strength stacks without also multiplying its lifetime.
			stats.duration = maxf(stats.duration, extra.duration)
		stats.intensity += extra.intensity
		recipient.sources.append_array(added.sources)
		if not is_nan(stats.coin_amount):
			stats.coin_amount += extra.coin_amount
		return true
	return false

static func _same_footprint(a: BehaviorParameters, b: BehaviorParameters) -> bool:
	return is_equal_approx(a.radius, b.radius) \
		and (is_nan(a.reach) and is_nan(b.reach) or is_equal_approx(a.reach, b.reach)) \
		and (is_nan(a.critical) and is_nan(b.critical) or is_equal_approx(a.critical, b.critical))

static func _uses_intensity(effect: String) -> bool:
	return effect in ["poison", "burn", "bleed", "volatile"]

func with_support(bonuses: Dictionary[String, float]) -> TowerConfiguration:
	if bonuses.is_empty():
		return self
	var configuration := TowerConfiguration.new()
	configuration.terrain_applied = terrain_applied
	configuration.support_bonuses = bonuses
	configuration.influence = influence
	for resolved in behaviors:
		var behavior := resolved.behavior
		if behavior.trigger != GameplayBehavior.Trigger.PERIODIC:
			configuration.behaviors.append(resolved)
			continue
		var attacks := behavior.targeting == GameplayBehavior.Targeting.NEAREST_ENEMY
		var rate: float = 1.0 + bonuses.get("behavior_rate", 0.0)
		var damage := 1.0
		var reach := 1.0
		if attacks:
			rate += bonuses.get("attack_rate", 0.0)
			damage += bonuses.get("damage_boost", 0.0)
			reach += bonuses.get("range_boost", 0.0)
		if influence and attacks:
			rate += bonuses.get("wind", 0.0)
			damage += bonuses.get("fire", 0.0)
			reach += bonuses.get("earth", 0.0)
		if not influence and rate == 1.0 and damage == 1.0 and reach == 1.0:
			configuration.behaviors.append(resolved)
			continue
		var supported := resolved.with_damage_multiplier(damage)
		supported.cooldown_rate = rate if influence else minf(rate, resolved.parameters.interval / MIN_INTERVAL)
		if influence:
			supported.parameters.critical += bonuses.get("lightning", 0.0)
		supported.parameters.interval /= supported.cooldown_rate
		supported.parameters.reach *= reach
		configuration.behaviors.append(supported)
	return configuration

# Apply after deriving attachments and merging effect overrides so each effect scales once.
static func _apply_terrain(resolved: ResolvedBehavior, terrain: LevelDefinition.Terrain) -> bool:
	var applied := false
	var behavior := resolved.behavior
	var stats := resolved.parameters
	var attacks := behavior.trigger == GameplayBehavior.Trigger.PERIODIC \
		and behavior.targeting == GameplayBehavior.Targeting.NEAREST_ENEMY
	match terrain:
		LevelDefinition.Terrain.RNG:
			if attacks and stats.reach > 0.0:
				stats.reach *= 2.0
				applied = true
		LevelDefinition.Terrain.GOLD:
			if behavior.effects.has("coins") and stats.coin_amount > 0.0:
				stats.coin_amount *= 2.0
				applied = true
		LevelDefinition.Terrain.SPD:
			if attacks and stats.interval > MIN_INTERVAL:
				stats.interval = maxf(MIN_INTERVAL, stats.interval / 2.0)
				applied = true
	for effect in behavior.effects:
		var base := resolved.parameters_for(effect)
		var damage := terrain == LevelDefinition.Terrain.DMG and effect == "lightning" and base.damage > 0.0
		var rate := ((terrain == LevelDefinition.Terrain.DMG and effect in ["burn", "poison", "bleed", "volatile"]) \
			or (terrain == LevelDefinition.Terrain.BURN and effect == "burn") \
			or (terrain == LevelDefinition.Terrain.PSN and effect == "poison")) and base.intensity > 0.0
		if damage or rate:
			var modified := base.copy()
			if damage: modified.damage *= 2.0
			if rate: modified.intensity *= 2.0
			resolved.effect_parameters[effect] = modified
			applied = true
	if terrain == LevelDefinition.Terrain.DMG and stats.damage > 0.0 \
			and (behavior.effects.has("physical") or (attacks and resolved.control_impact)):
		stats.damage *= 2.0
		resolved.displacement_damage_scale = 0.5
		applied = true
	for secondary in resolved.secondaries:
		applied = _apply_terrain(secondary, terrain) or applied
	return applied

static func incoming_support(cell: Vector2i, towers: Array[TowerInstance],
		prospective: Dictionary[Vector2i, TowerConfiguration] = {}) -> Dictionary[String, float]:
	var bonuses: Dictionary[String, float] = {}
	for source in towers:
		var configuration: TowerConfiguration = prospective.get(source.cell, source.configuration)
		if configuration.influence:
			configuration.influence.contribute(source.cell.distance_squared_to(cell), bonuses)
		if source.cell == cell:
			continue
		for resolved in configuration.behaviors:
			if is_support(resolved):
				_add_support(resolved, source.cell.distance_squared_to(cell), bonuses)
	return bonuses

static func refresh_support(towers: Array[TowerInstance]) -> void:
	for tower in towers:
		tower.support_bonuses = incoming_support(tower.cell, towers)
		tower.effective_configuration = tower.configuration.with_support(tower.support_bonuses)

static func is_support(resolved: ResolvedBehavior) -> bool:
	return resolved.behavior.trigger == GameplayBehavior.Trigger.PASSIVE \
		and resolved.behavior.targeting == GameplayBehavior.Targeting.NEARBY_ALLIES

static func _add_support(resolved: ResolvedBehavior, distance_squared: int, bonuses: Dictionary[String, float]) -> void:
	if distance_squared > resolved.parameters.radius ** 2:
		return
	for effect in resolved.behavior.effects:
		bonuses[effect] = bonuses.get(effect, 0.0) + resolved.parameters_for(effect).intensity

static func _utility_parameters(behavior: GameplayBehavior, power: float, rate: float,
		area: float) -> BehaviorParameters:
	var overrides := behavior.overrides
	var result := BehaviorParameters.new()
	result.coin_amount = BehaviorParameters.base_value(overrides.coin_amount, 0.0) * power
	result.intensity = BehaviorParameters.base_value(overrides.intensity, 0.0) * power
	result.radius = BehaviorParameters.base_value(overrides.radius, 0.0) * area
	if behavior.trigger == GameplayBehavior.Trigger.PERIODIC:
		result.interval = maxf(MIN_INTERVAL, BehaviorParameters.base_value(overrides.interval, 1.0) / rate)
	return result

static func _attach_effects(resolved: ResolvedBehavior, upgrades: Array[UpgradeDefinition]) -> void:
	var effects := resolved.behavior.effects.duplicate()
	var base := resolved.parameters.copy()
	for upgrade in upgrades:
		for effect: String in upgrade.effect_factors:
			var factors := upgrade.effect_factors[effect]
			var contribution := base.copy()
			contribution.damage *= BehaviorParameters.base_value(factors.damage, 1.0)
			contribution.duration *= BehaviorParameters.base_value(factors.duration, 1.0)
			contribution.intensity *= BehaviorParameters.base_value(factors.intensity, 1.0)
			_scale(contribution, [effect], upgrade.weight)
			if effects.has(effect):
				var existing := resolved.parameters_for(effect)
				if effect == "physical":
					resolved.parameters.damage += contribution.damage
					continue
				if effect == "lightning":
					contribution.damage += existing.damage
				elif _uses_intensity(effect):
					contribution.intensity += existing.intensity
					contribution.duration = maxf(contribution.duration, existing.duration)
				elif effect not in ["pull", "rewind", "knockback"]:
					contribution.duration += existing.duration
			else:
				effects.append(effect)
				if effect == "physical":
					continue
			resolved.effect_parameters[effect] = contribution
	if effects != resolved.behavior.effects:
		resolved.behavior = resolved.behavior.with_effects(effects)

static func _has_only_control_effects(effects: Array[String]) -> bool:
	for effect in effects:
		if effect in ["physical", "poison", "burn", "bleed", "lightning"]:
			return false
	return true

static func _attach_secondary(parent: ResolvedBehavior, behavior: GameplayBehavior, area: float,
		identity: String, weight := 1.0) -> void:
	var base := parent.parameters
	var overrides := behavior.overrides
	var parameters := BehaviorParameters.new()
	parameters.damage = base.damage * BehaviorParameters.base_value(overrides.damage, 0.0)
	parameters.duration = base.duration * BehaviorParameters.base_value(overrides.duration, 1.0)
	parameters.radius = BehaviorParameters.base_value(overrides.radius, 0.0) * area
	parameters.intensity = base.intensity * BehaviorParameters.base_value(overrides.intensity, 1.0)
	_scale(parameters, behavior.effects, weight)
	var secondary := ResolvedBehavior.new()
	secondary.behavior = behavior
	secondary.specification = behavior
	secondary.semantic_id = identity
	secondary.sources = [identity]
	secondary.parameters = parameters
	if not _reinforce(parent.secondaries, secondary):
		parent.secondaries.append(secondary)

static func _attack_parameters(score: int, behavior: GameplayBehavior, bonuses: Dictionary) -> BehaviorParameters:
	var budget := float(score)
	var tuning: Array = TUNING[behavior.delivery]
	var allocation := float(tuning[0]) * (0.74 if behavior.effects.size() >= 2 else 1.0)
	if behavior.piercing:
		allocation *= 0.86
	var damage := (2.3 + 0.84 * budget) * allocation
	var reach := float(tuning[2]) + minf(0.65, budget * 0.032)
	var duration := 1.2 + minf(1.1, budget * 0.085)
	var overrides := behavior.overrides
	var damage_factor := 1.0 + float(bonuses.get("damage", 0.0))
	var result := BehaviorParameters.new()
	result.damage = BehaviorParameters.base_value(overrides.damage, damage) * damage_factor
	result.interval = BehaviorParameters.base_value(overrides.interval, tuning[1])
	result.reach = BehaviorParameters.base_value(overrides.reach, reach) * (1.0 + float(bonuses.get("range", 0.0)))
	result.radius = BehaviorParameters.base_value(overrides.radius, tuning[3])
	result.duration = BehaviorParameters.base_value(overrides.duration, duration) * (1.0 + float(bonuses.get("duration", 0.0)))
	result.intensity = BehaviorParameters.base_value(overrides.intensity, damage * 0.56 / duration) * damage_factor
	result.critical = clampf(BehaviorParameters.base_value(overrides.critical, 0.0) + float(bonuses.get("critical", 0.0)), 0.0, 1.0)
	return result

static func _elemental(definition: TowerDefinition, bonuses: Dictionary,
		terrain: LevelDefinition.Terrain, passives: Dictionary) -> TowerConfiguration:
	var rules := definition.elemental_rules
	var base := rules.identity(definition.entry.word)
	var row := rules.identity(bonuses[Vector2i.RIGHT].word) if bonuses.has(Vector2i.RIGHT) else null
	var column := rules.identity(bonuses[Vector2i.DOWN].word) if bonuses.has(Vector2i.DOWN) else null
	var result := TowerDefinition.ElementRules.resolve(base, row, column)
	var local := TowerDefinition.new()
	local.entry = definition.entry
	var attack := TowerDefinition.ElementRules.attack(result)
	var budget := base.score + (result.power - base.score) * board_strength(passives) * 4.0
	attack.overrides.damage = (2.3 + 0.84 * budget) * float(TUNING[attack.delivery][0])
	local.behaviors = [attack]
	var configuration := resolve(local, {}, [], terrain, passives)
	if rules.influence:
		configuration.influence = ElementalInfluence.new(result.element, result.affinity)
	return configuration
