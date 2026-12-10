class_name UpgradeDefinition
extends RefCounted

# Provisional fixtures. Every other playable word uses the generic power bonus.
const FIXTURE_WORDS := ["RAPID", "CHILLING", "EXPLOSIVE", "VENOMOUS", "GIANT"]

var word: String
var score: int
var power_bonus: float
var attack_rate_bonus: float
var area_bonus: float
var added_effect: String
var effect_duration_factor: float
var effect_intensity_factor: float
var projectile_impact: GameplayBehavior

static func for_word(spelling: String, scrabble_score: int) -> UpgradeDefinition:
	var upgrade := UpgradeDefinition.new()
	upgrade.word = spelling
	upgrade.score = scrabble_score
	upgrade.power_bonus = 0.08 + 0.006 * scrabble_score
	if spelling in FIXTURE_WORDS:
		upgrade.power_bonus = 0.03 + 0.003 * scrabble_score
	match spelling:
		"RAPID":
			upgrade.attack_rate_bonus = 0.18 + 0.015 * scrabble_score
		"CHILLING":
			upgrade.added_effect = "slow"
			upgrade.effect_duration_factor = 0.70 + 0.02 * scrabble_score
		"VENOMOUS":
			upgrade.added_effect = "poison"
			upgrade.effect_duration_factor = 0.85 + 0.02 * scrabble_score
			upgrade.effect_intensity_factor = 0.35 + 0.02 * scrabble_score
		"GIANT":
			upgrade.area_bonus = 0.22 + 0.02 * scrabble_score
		"EXPLOSIVE":
			var impact := GameplayBehavior.new()
			impact.trigger = GameplayBehavior.Trigger.ON_HIT
			impact.targeting = GameplayBehavior.Targeting.IMPACT_AREA
			impact.effects = ["physical"]
			impact.overrides.radius = 0.8 + 0.025 * scrabble_score
			impact.overrides.damage = 0.22 + 0.015 * scrabble_score
			upgrade.projectile_impact = impact
	return upgrade
