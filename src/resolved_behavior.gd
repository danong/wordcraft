class_name ResolvedBehavior
extends RefCounted

var behavior: GameplayBehavior
var specification: GameplayBehavior
var semantic_id: String
var sources: Array[String] = []
var parameters: BehaviorParameters
var secondaries: Array[ResolvedBehavior] = []
var effect_parameters: Dictionary[String, BehaviorParameters] = {}
var control_impact: bool
var piercing: bool
var cooldown_rate := 1.0
var displacement_damage_scale := 1.0

func parameters_for(effect: String) -> BehaviorParameters:
	return effect_parameters.get(effect, parameters)

func with_damage_multiplier(multiplier: float) -> ResolvedBehavior:
	var amplified := ResolvedBehavior.new()
	amplified.behavior = behavior
	amplified.specification = specification
	amplified.semantic_id = semantic_id
	amplified.sources = sources
	amplified.parameters = _amplified_parameters(parameters, multiplier)
	amplified.control_impact = control_impact
	amplified.piercing = piercing
	amplified.displacement_damage_scale = displacement_damage_scale
	for effect in effect_parameters:
		amplified.effect_parameters[effect] = _amplified_parameters(effect_parameters[effect], multiplier)
	for secondary in secondaries:
		amplified.secondaries.append(secondary.with_damage_multiplier(multiplier))
	return amplified

static func _amplified_parameters(base: BehaviorParameters, multiplier: float) -> BehaviorParameters:
	var result := base.copy()
	result.damage *= multiplier
	result.intensity *= multiplier
	return result


func retained_from(previous: Array[ResolvedBehavior]) -> int:
	for index in previous.size():
		if previous[index].semantic_id == semantic_id:
			return index
	for index in previous.size():
		for source in sources:
			if source in previous[index].sources:
				return index
	return -1
