class_name TowerConfiguration
extends RefCounted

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
		stack_self_upgrades := true) -> TowerConfiguration:
	var ordered: Array[UpgradeDefinition] = []
	for upgrade in upgrades:
		if upgrade != null:
			ordered.append(upgrade)
	ordered.sort_custom(func(a: UpgradeDefinition, b: UpgradeDefinition) -> bool: return a.word < b.word)
	var power := 1.0
	var rate := 1.0
	var area := 1.0
	var piercing := false
	var modifiers: Dictionary[String, float] = {}
	for upgrade in ordered:
		power += upgrade.power_bonus
		rate += upgrade.behavior_rate_bonus
		area += upgrade.area_bonus
		piercing = piercing or upgrade.piercing
		for parameter: String in upgrade.modifiers:
			modifiers[parameter] = modifiers.get(parameter, 0.0) + upgrade.modifiers[parameter]
	rate += modifiers.get("interval", 0.0)
	var radius_bonus: float = 1.0 + modifiers.get("radius", 0.0)
	var configuration := TowerConfiguration.new()
	var behaviors := definition.behaviors.duplicate()
	var sources: Dictionary[GameplayBehavior, String] = {}
	var behavior_scores: Dictionary[GameplayBehavior, int] = {}
	var projectile_attachments: Array[GameplayBehavior] = []
	for upgrade in ordered:
		if upgrade.added_behavior != null:
			behaviors.append(upgrade.added_behavior)
			sources[upgrade.added_behavior] = upgrade.word
		if upgrade.projectile_impact != null:
			projectile_attachments.append(upgrade.projectile_impact)
		for added in upgrade.added_behaviors:
			if added.trigger == GameplayBehavior.Trigger.ON_HIT:
				projectile_attachments.append(added)
			else:
				behaviors.append(added)
				sources[added] = upgrade.word
				behavior_scores[added] = upgrade.score
	var base_behaviors: Array[ResolvedBehavior] = []
	var occurrences: Dictionary[String, int] = {}
	for behavior in behaviors:
		var resolved := ResolvedBehavior.new()
		resolved.behavior = behavior
		resolved.specification = behavior
		var key := "%s:%s" % [sources.get(behavior, ""), behavior.semantic_id()]
		var occurrence := int(occurrences.get(key, 0))
		resolved.semantic_id = "%s:%d" % [key, occurrence]
		occurrences[key] = occurrence + 1
		resolved.piercing = behavior.delivery == "projectile" and (behavior.modifier == "pierce" or piercing)
		if TUNING.has(behavior.delivery):
			resolved.control_impact = _has_only_control_effects(behavior.effects)
			var score: int = behavior_scores.get(behavior, definition.entry.score)
			var parameters := _attack_parameters(score, behavior, bonuses)
			resolved.parameters = parameters
			parameters.damage *= power * (1.0 + modifiers.get("damage", 0.0))
			parameters.intensity *= power * (1.0 + modifiers.get("intensity", 0.0))
			parameters.duration *= 1.0 + modifiers.get("duration", 0.0)
			parameters.interval = maxf(MIN_INTERVAL, parameters.interval / rate)
			parameters.reach *= 1.0 + modifiers.get("reach", 0.0)
			if behavior.delivery == "aura":
				parameters.reach *= area
			elif behavior.delivery in ["pulse", "field", "chain"]:
				parameters.radius *= area * radius_bonus
			_add_effects(resolved, ordered)
			if resolved.behavior.effects.has("physical"):
				parameters.critical = clampf(parameters.critical + modifiers.get("critical", 0.0), 0.0, 1.0)
		else:
			resolved.parameters = _utility_parameters(behavior, power, rate, area)
			resolved.parameters.coin_amount *= 1.0 + modifiers.get("coin_amount", 0.0)
			resolved.parameters.intensity *= 1.0 + modifiers.get("intensity", 0.0)
			resolved.parameters.radius *= radius_bonus
		if behavior.secondary != null:
			_attach_secondary(resolved, behavior.secondary, area * radius_bonus)
		if behavior.delivery == "projectile":
			for attachment in projectile_attachments:
				_attach_secondary(resolved, attachment, area * radius_bonus)
		if terrain in LevelDefinition.ENHANCEMENTS and _apply_terrain(resolved, terrain):
			configuration.terrain_applied = true
		var source: String = sources.get(behavior, "")
		if stack_self_upgrades and not source.is_empty() and definition.entry != null \
				and source == definition.entry.word and _stack_behavior(base_behaviors, resolved):
			continue
		configuration.behaviors.append(resolved)
		if source.is_empty():
			base_behaviors.append(resolved)
	return configuration

static func _stack_behavior(bases: Array[ResolvedBehavior], added: ResolvedBehavior) -> bool:
	var extra := added.parameters
	var effects := added.behavior.effects
	for base in bases:
		if base.specification.semantic_id() != added.specification.semantic_id() \
				or base.behavior.effects != effects or not base.secondaries.is_empty() \
				or not added.secondaries.is_empty() or base.piercing != added.piercing:
			continue
		var stats := base.parameters
		if not is_equal_approx(stats.radius, extra.radius):
			continue
		if effects == ["physical"] and added.behavior.delivery != "field" \
				and is_equal_approx(stats.reach, extra.reach) \
				and is_equal_approx(stats.critical, extra.critical):
			stats.damage += extra.damage * stats.interval / extra.interval
			return true
		if effects == ["coins"]:
			var multiplier := 1.0
			if added.behavior.trigger == GameplayBehavior.Trigger.PERIODIC:
				multiplier = stats.interval / extra.interval
			stats.coin_amount += extra.coin_amount * multiplier
			return true
		if _is_support(base):
			stats.intensity += extra.intensity
			return true
	return false

func with_support(bonuses: Dictionary[String, float]) -> TowerConfiguration:
	if bonuses.is_empty():
		return self
	var configuration := TowerConfiguration.new()
	configuration.terrain_applied = terrain_applied
	configuration.support_bonuses = bonuses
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
		if rate == 1.0 and damage == 1.0 and reach == 1.0:
			configuration.behaviors.append(resolved)
			continue
		var supported := resolved.with_damage_multiplier(damage)
		supported.cooldown_rate = minf(rate, resolved.parameters.interval / MIN_INTERVAL)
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
		if source.cell == cell:
			continue
		var configuration: TowerConfiguration = prospective.get(source.cell, source.configuration)
		for resolved in configuration.behaviors:
			if _is_support(resolved):
				_add_support(resolved, source.cell.distance_squared_to(cell), bonuses)
	return bonuses

static func refresh_support(towers: Array[TowerInstance]) -> void:
	for tower in towers:
		tower.support_bonuses = {}
	for source in towers:
		for resolved in source.configuration.behaviors:
			if not _is_support(resolved):
				continue
			for recipient in towers:
				if source != recipient:
					_add_support(resolved, source.cell.distance_squared_to(recipient.cell), recipient.support_bonuses)
	for tower in towers:
		tower.effective_configuration = tower.configuration.with_support(tower.support_bonuses)

static func _is_support(resolved: ResolvedBehavior) -> bool:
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

static func _add_effects(resolved: ResolvedBehavior, upgrades: Array[UpgradeDefinition]) -> void:
	var effects := resolved.behavior.effects.duplicate()
	var base := resolved.parameters
	for upgrade in upgrades:
		for effect in upgrade.added_effects:
			var merged := BehaviorParameters.new()
			merged.damage = base.damage * upgrade.effect_damage_factor
			merged.duration = base.duration * upgrade.effect_duration_factor
			merged.intensity = base.intensity * upgrade.effect_intensity_factor
			_merge_effect(resolved, effects, effect, merged)
		for effect: String in upgrade.effect_factors:
			var factors := upgrade.effect_factors[effect]
			var merged := BehaviorParameters.new()
			merged.damage = base.damage * BehaviorParameters.base_value(factors.damage, 1.0)
			merged.duration = base.duration * BehaviorParameters.base_value(factors.duration, 1.0)
			merged.intensity = base.intensity * BehaviorParameters.base_value(factors.intensity, 1.0)
			_merge_effect(resolved, effects, effect, merged)
			resolved.control_impact = _has_only_control_effects(effects)
	if effects != resolved.behavior.effects:
		resolved.behavior = resolved.behavior.with_effects(effects)

static func _merge_effect(resolved: ResolvedBehavior, effects: Array[String], effect: String,
		merged: BehaviorParameters) -> void:
	if effects.has(effect):
		var existing := resolved.parameters_for(effect)
		merged.damage = maxf(existing.damage, merged.damage)
		merged.duration = maxf(existing.duration, merged.duration)
		merged.intensity = maxf(existing.intensity, merged.intensity)
	else:
		effects.append(effect)
	resolved.effect_parameters[effect] = merged

static func _has_only_control_effects(effects: Array[String]) -> bool:
	for effect in effects:
		if effect in ["physical", "poison", "burn", "bleed", "lightning"]:
			return false
	return true

static func _attach_secondary(parent: ResolvedBehavior, behavior: GameplayBehavior, area: float) -> void:
	var base := parent.parameters
	var overrides := behavior.overrides
	var parameters := BehaviorParameters.new()
	parameters.damage = base.damage * BehaviorParameters.base_value(overrides.damage, 0.0)
	parameters.duration = base.duration * BehaviorParameters.base_value(overrides.duration, 1.0)
	parameters.radius = BehaviorParameters.base_value(overrides.radius, 0.0) * area
	parameters.intensity = base.intensity * BehaviorParameters.base_value(overrides.intensity, 1.0)
	# Equivalent attachments share one execution within this projectile batch.
	for attached in parent.secondaries:
		var existing := attached.behavior
		var stats := attached.parameters
		if existing.targeting == behavior.targeting and existing.hit_condition == behavior.hit_condition \
				and existing.effects == behavior.effects and stats.damage == parameters.damage \
				and stats.duration == parameters.duration and stats.radius == parameters.radius \
				and stats.intensity == parameters.intensity:
			return
	var secondary := ResolvedBehavior.new()
	secondary.behavior = behavior
	secondary.specification = behavior
	var key := behavior.semantic_id()
	var occurrence := 0
	for attached: ResolvedBehavior in parent.secondaries:
		occurrence += int(attached.specification.semantic_id() == key)
	secondary.semantic_id = "%s:%d" % [key, occurrence]
	secondary.parameters = parameters
	parent.secondaries.append(secondary)

static func _attack_parameters(score: int, behavior: GameplayBehavior, bonuses: Dictionary) -> BehaviorParameters:
	var budget := float(score)
	var tuning: Array = TUNING[behavior.delivery]
	var allocation := float(tuning[0]) * (0.74 if behavior.effects.size() >= 2 else 1.0)
	if behavior.modifier in ["pierce", "spread"]:
		allocation *= 0.86
	var damage := (2.3 + 0.84 * budget) * allocation
	var reach := float(tuning[2]) + minf(0.65, budget * 0.032)
	if behavior.modifier == "critical":
		reach += 0.42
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
	result.critical = clampf(BehaviorParameters.base_value(overrides.critical, 0.30 if behavior.modifier == "critical" else 0.0) + float(bonuses.get("critical", 0.0)), 0.0, 1.0)
	return result
