class_name ResolvedBehavior
extends RefCounted

var behavior: GameplayBehavior
var specification: GameplayBehavior
var parameters: BehaviorParameters
var secondaries: Array[ResolvedBehavior] = []
var effect_parameters: Dictionary[String, BehaviorParameters] = {}
var control_impact: bool
var piercing: bool
var cooldown_rate := 1.0

func parameters_for(effect: String) -> BehaviorParameters:
	return effect_parameters.get(effect, parameters)

func with_damage_multiplier(multiplier: float) -> ResolvedBehavior:
	var amplified := ResolvedBehavior.new()
	amplified.behavior = behavior
	amplified.specification = specification
	amplified.parameters = _amplified_parameters(parameters, multiplier)
	amplified.control_impact = control_impact
	amplified.piercing = piercing
	for effect in effect_parameters:
		amplified.effect_parameters[effect] = _amplified_parameters(effect_parameters[effect], multiplier)
	for secondary in secondaries:
		amplified.secondaries.append(secondary.with_damage_multiplier(multiplier))
	return amplified

static func _amplified_parameters(base: BehaviorParameters, multiplier: float) -> BehaviorParameters:
	var result := BehaviorParameters.new()
	result.damage = base.damage * multiplier
	result.intensity = base.intensity * multiplier
	result.interval = base.interval
	result.reach = base.reach
	result.radius = base.radius
	result.duration = base.duration
	result.critical = base.critical
	result.coin_amount = base.coin_amount
	return result
