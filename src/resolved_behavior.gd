class_name ResolvedBehavior
extends RefCounted

var behavior: GameplayBehavior
var parameters: BehaviorParameters
var secondaries: Array[ResolvedBehavior] = []
var effect_parameters: Dictionary[String, BehaviorParameters] = {}
var control_impact: bool
var piercing: bool

func parameters_for(effect: String) -> BehaviorParameters:
	return effect_parameters.get(effect, parameters)
