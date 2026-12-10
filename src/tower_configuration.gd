class_name TowerConfiguration
extends RefCounted

const TUNING := {
	"projectile": [1.0, 0.95, 3.0, 0.0],
	"aura": [0.56, 0.78, 2.15, 0.0],
	"beam": [0.67, 1.14, 3.6, 0.0],
	"pulse": [0.63, 1.26, 2.8, 1.2],
}

var behaviors: Array[ResolvedBehavior] = []

static func resolve(definition: TowerDefinition, bonuses: Dictionary) -> TowerConfiguration:
	var configuration := TowerConfiguration.new()
	for behavior in definition.behaviors:
		var resolved := ResolvedBehavior.new()
		resolved.behavior = behavior
		resolved.parameters = behavior.overrides
		if TUNING.has(behavior.delivery):
			resolved.parameters = _attack_parameters(definition.entry.score, behavior, bonuses)
		if behavior.secondary != null:
			var secondary := ResolvedBehavior.new()
			secondary.behavior = behavior.secondary
			secondary.parameters = BehaviorParameters.new()
			secondary.parameters.duration = resolved.parameters.duration
			secondary.parameters.radius = BehaviorParameters.base_value(behavior.secondary.overrides.radius, 0.0)
			secondary.parameters.intensity = resolved.parameters.intensity * BehaviorParameters.base_value(behavior.secondary.overrides.intensity, 1.0)
			resolved.secondary = secondary
		configuration.behaviors.append(resolved)
	return configuration

static func _attack_parameters(score: int, behavior: GameplayBehavior, bonuses: Dictionary) -> BehaviorParameters:
	var budget := float(score)
	var tuning: Array = TUNING[behavior.delivery]
	var allocation := float(tuning[0]) * (0.74 if behavior.effects.size() == 2 else 1.0)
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
	result.intensity = damage * 0.56 / duration * damage_factor
	result.critical = clampf(BehaviorParameters.base_value(overrides.critical, 0.30 if behavior.modifier == "critical" else 0.0) + float(bonuses.get("critical", 0.0)), 0.0, 1.0)
	return result
