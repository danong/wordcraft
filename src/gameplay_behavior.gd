class_name GameplayBehavior
extends RefCounted

enum Trigger { PERIODIC, ON_HIT }
enum Targeting { NONE, NEAREST_ENEMY, HIT_TARGET, NEARBY_ENEMIES, IMPACT_AREA }
enum HitCondition { ALWAYS, PRIMARY_ALREADY_POISONED }

var trigger: Trigger = Trigger.PERIODIC
var targeting: Targeting = Targeting.NONE
var hit_condition: HitCondition = HitCondition.ALWAYS
var delivery: String
var effects: Array[String] = []
var modifier: String
var overrides := BehaviorParameters.new()
var secondary: GameplayBehavior

func with_effects(resolved_effects: Array[String]) -> GameplayBehavior:
	var copy := GameplayBehavior.new()
	copy.trigger = trigger
	copy.targeting = targeting
	copy.hit_condition = hit_condition
	copy.delivery = delivery
	copy.effects = resolved_effects
	copy.modifier = modifier
	copy.overrides = overrides
	copy.secondary = secondary
	return copy
