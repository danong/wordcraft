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
var influence: ElementalInfluence
var terrain_applied := false
var support_bonuses: Dictionary[String, float] = {}

static func resolve(definition: TowerDefinition, bonuses: Dictionary,
		terrain := LevelDefinition.Terrain.ORDINARY,
		passives: Dictionary = {}) -> TowerConfiguration:
	if definition.elemental_rules != null:
		return _elemental(definition, bonuses, terrain, passives)
	var power := 1.0
	var length := definition.word.length()
	if length == 3:
		power += float(passives.get("short", 0.0))
	elif length >= 6:
		power += float(passives.get("long", 0.0))

	var configuration := TowerConfiguration.new()
	for index in definition.behaviors.size():
		var behavior := definition.behaviors[index]
		var resolved := _resolve_spec(behavior, definition.score, passives, power, "base:%d" % index)
		if behavior.secondary != null:
			_attach_secondary(resolved, behavior.secondary)
		if terrain in LevelDefinition.ENHANCEMENTS and _apply_terrain(resolved, terrain):
			configuration.terrain_applied = true
		configuration.behaviors.append(resolved)
	return configuration

static func board_strength(passives: Dictionary) -> float:
	return 0.25 * (1.0 + float(passives.get("board", 0.0)))

static func _resolve_spec(behavior: GameplayBehavior, score: int,
		modifiers: Dictionary, power: float, identity: String) -> ResolvedBehavior:
	var resolved := ResolvedBehavior.new()
	resolved.behavior = behavior
	resolved.semantic_id = identity
	resolved.piercing = behavior.delivery == "projectile" and behavior.piercing
	var area: float = 1.0 + modifiers.get("radius", 0.0)
	var rate: float = 1.0 + modifiers.get("interval", 0.0)
	resolved.control_impact = _has_only_control_effects(behavior.effects)
	var stats := _attack_parameters(score, behavior)
	resolved.parameters = stats
	stats.damage *= power * (1.0 + modifiers.get("damage", 0.0) + modifiers.get(behavior.delivery, 0.0))
	stats.intensity *= power
	stats.interval = maxf(MIN_INTERVAL, stats.interval / rate)
	stats.reach *= 1.0 + modifiers.get("reach", 0.0)
	if behavior.delivery in ["pulse", "field", "chain"]:
		stats.radius *= area
	if behavior.effects.has("physical"):
		var critical: float = modifiers.get("critical", 0.0)
		if behavior.element in ["", "physical"]:
			critical += modifiers.get("physical_critical", 0.0)
		stats.critical = clampf(stats.critical + critical, 0.0, 1.0)
	return resolved

func with_support(bonuses: Dictionary[String, float]) -> TowerConfiguration:
	if bonuses.is_empty():
		return self
	var configuration := TowerConfiguration.new()
	configuration.terrain_applied = terrain_applied
	configuration.support_bonuses = bonuses
	configuration.influence = influence
	for resolved in behaviors:
		var supported := resolved.with_damage_multiplier(1.0 + bonuses.get("fire", 0.0))
		supported.cooldown_rate = 1.0 + bonuses.get("wind", 0.0)
		supported.parameters.critical += bonuses.get("lightning", 0.0)
		supported.parameters.interval /= supported.cooldown_rate
		supported.parameters.reach *= 1.0 + bonuses.get("earth", 0.0)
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
	return bonuses

static func refresh_support(towers: Array[TowerInstance]) -> void:
	for tower in towers:
		tower.support_bonuses = incoming_support(tower.cell, towers)
		tower.effective_configuration = tower.configuration.with_support(tower.support_bonuses)

static func _has_only_control_effects(effects: Array[String]) -> bool:
	for effect in effects:
		if effect in ["physical", "poison", "burn", "bleed", "lightning"]:
			return false
	return true

static func _attach_secondary(parent: ResolvedBehavior, behavior: GameplayBehavior) -> void:
	var base := parent.parameters
	var overrides := behavior.overrides
	var parameters := BehaviorParameters.new()
	parameters.damage = base.damage * BehaviorParameters.base_value(overrides.damage, 0.0)
	parameters.duration = base.duration * BehaviorParameters.base_value(overrides.duration, 1.0)
	parameters.radius = BehaviorParameters.base_value(overrides.radius, 0.0)
	parameters.intensity = base.intensity * BehaviorParameters.base_value(overrides.intensity, 1.0)
	var secondary := ResolvedBehavior.new()
	secondary.behavior = behavior
	secondary.parameters = parameters
	parent.secondaries.append(secondary)

static func _attack_parameters(score: int, behavior: GameplayBehavior) -> BehaviorParameters:
	var budget := float(score)
	var tuning: Array = TUNING[behavior.delivery]
	var allocation := float(tuning[0]) * (0.74 if behavior.effects.size() >= 2 else 1.0)
	if behavior.piercing:
		allocation *= 0.86
	var damage := (2.3 + 0.84 * budget) * allocation
	var reach := float(tuning[2]) + minf(0.65, budget * 0.032)
	var duration := 1.2 + minf(1.1, budget * 0.085)
	var overrides := behavior.overrides
	var result := BehaviorParameters.new()
	result.damage = BehaviorParameters.base_value(overrides.damage, damage)
	result.interval = BehaviorParameters.base_value(overrides.interval, tuning[1])
	result.reach = BehaviorParameters.base_value(overrides.reach, reach)
	result.radius = BehaviorParameters.base_value(overrides.radius, tuning[3])
	result.duration = BehaviorParameters.base_value(overrides.duration, duration)
	result.intensity = BehaviorParameters.base_value(overrides.intensity, damage * 0.56 / duration)
	result.critical = clampf(BehaviorParameters.base_value(overrides.critical, 0.0), 0.0, 1.0)
	return result

static func _elemental(definition: TowerDefinition, bonuses: Dictionary,
		terrain: LevelDefinition.Terrain, passives: Dictionary) -> TowerConfiguration:
	var rules := definition.elemental_rules
	var base := rules.identity(definition.word)
	var row := rules.identity(bonuses[Vector2i.RIGHT]) if bonuses.has(Vector2i.RIGHT) else null
	var column := rules.identity(bonuses[Vector2i.DOWN]) if bonuses.has(Vector2i.DOWN) else null
	var result := TowerDefinition.ElementRules.resolve(base, row, column)
	var local := TowerDefinition.new()
	local.word = definition.word
	local.score = definition.score
	var attack := TowerDefinition.ElementRules.attack(result)
	var budget := base.score + (result.power - base.score) * board_strength(passives) * 4.0
	attack.overrides.damage = (2.3 + 0.84 * budget) * float(TUNING[attack.delivery][0])
	local.behaviors = [attack]
	var configuration := resolve(local, {}, terrain, passives)
	configuration.influence = ElementalInfluence.new(result.element, result.affinity)
	return configuration
