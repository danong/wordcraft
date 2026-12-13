class_name UpgradeDefinition
extends RefCounted

var weight := 1.0
var source := "upgrade"
var word: String
var score: int
var power_bonus: float
var piercing: bool
var modifiers: Dictionary[String, float] = {}
var effect_factors: Dictionary[String, BehaviorParameters] = {}
var added_behaviors: Array[GameplayBehavior] = []

static func with_power(spelling: String, scrabble_score: int, bonus: float) -> UpgradeDefinition:
	var upgrade := UpgradeDefinition.new()
	upgrade.word = spelling
	upgrade.score = scrabble_score
	upgrade.power_bonus = bonus
	return upgrade

# The spelling breaks exact mechanical ties and identifies the installed source.
func composition_key(include_word := true) -> String:
	var factors: Array = []
	for effect in effect_factors:
		factors.append([effect, effect_factors[effect].signature()])
	var has_attack := added_behaviors.any(func(behavior: GameplayBehavior) -> bool: return not behavior.delivery.is_empty())
	return JSON.stringify([score if has_attack else 0, power_bonus, piercing, modifiers, factors,
		added_behaviors.map(func(behavior: GameplayBehavior) -> Array: return behavior.signature()), word if include_word else ""], "", true, true)

# Only the contribution has a weight. Catalog specifications remain read-only.
func weighted(factor: float, origin: String) -> UpgradeDefinition:
	var result := with_power(word, score, power_bonus * factor)
	result.source = origin
	result.weight = factor
	result.piercing = piercing
	for key in modifiers:
		result.modifiers[key] = modifiers[key] * factor
	result.effect_factors = effect_factors
	result.added_behaviors = added_behaviors
	return result
