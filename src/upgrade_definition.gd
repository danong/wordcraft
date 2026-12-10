class_name UpgradeDefinition
extends RefCounted

# Provisional fixtures. Every other playable word uses the generic power bonus.
const FIXTURE_WORDS := [
	"RAPID", "CHILLING", "EXPLOSIVE", "VENOMOUS", "GIANT", "MAGNETIC",
	"CONTAGIOUS", "PIERCING", "ELECTRIC", "WARP", "GOLDEN", "COACH",
]

var word: String
var score: int
var power_bonus: float
var behavior_rate_bonus: float
var area_bonus: float
var added_effects: Array[String] = []
var effect_damage_factor := 1.0
var effect_duration_factor := 1.0
var effect_intensity_factor: float
var piercing: bool
var projectile_impact: GameplayBehavior
var added_behavior: GameplayBehavior
var modifiers: Dictionary[String, float] = {}
var effect_factors: Dictionary[String, BehaviorParameters] = {}
var added_behaviors: Array[GameplayBehavior] = []

static func with_power(spelling: String, scrabble_score: int, bonus: float) -> UpgradeDefinition:
	var upgrade := UpgradeDefinition.new()
	upgrade.word = spelling
	upgrade.score = scrabble_score
	upgrade.power_bonus = bonus
	return upgrade

static func for_word(spelling: String, scrabble_score: int) -> UpgradeDefinition:
	var upgrade := with_power(spelling, scrabble_score, 0.08 + 0.006 * scrabble_score)
	if spelling in FIXTURE_WORDS:
		upgrade.power_bonus = 0.03 + 0.003 * scrabble_score
	match spelling:
		"RAPID":
			upgrade.behavior_rate_bonus = 0.18 + 0.015 * scrabble_score
		"GOLDEN":
			upgrade.added_behavior = GameplayBehavior.generate_coins(GameplayBehavior.Trigger.PERIODIC,
				0.5 + 0.025 * scrabble_score, 3.5)
		"COACH":
			upgrade.added_behavior = GameplayBehavior.support("damage_boost", 2.5,
				0.10 + 0.007 * scrabble_score)
		"CHILLING":
			upgrade.added_effects = ["slow", "chill"]
			upgrade.effect_duration_factor = 0.70 + 0.02 * scrabble_score
		"VENOMOUS":
			upgrade.added_effects = ["poison"]
			upgrade.effect_duration_factor = 0.85 + 0.02 * scrabble_score
			upgrade.effect_intensity_factor = 0.35 + 0.02 * scrabble_score
		"MAGNETIC":
			upgrade.added_effects = ["pull"]
		"CONTAGIOUS":
			upgrade.added_effects = ["contagion"]
			upgrade.effect_duration_factor = 1.0 + 0.02 * scrabble_score
		"PIERCING":
			upgrade.piercing = true
		"ELECTRIC":
			upgrade.added_effects = ["lightning"]
			upgrade.effect_damage_factor = 0.38 + 0.015 * scrabble_score
		"WARP":
			upgrade.added_effects = ["rewind"]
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
