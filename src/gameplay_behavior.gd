class_name GameplayBehavior
extends RefCounted

enum Trigger { PERIODIC, ON_HIT }
enum Targeting { NONE, NEAREST_ENEMY, HIT_TARGET, NEARBY_ENEMIES, IMPACT_AREA }
enum HitCondition { ALWAYS, PRIMARY_ALREADY_POISONED }

var trigger: Trigger = Trigger.PERIODIC
var targeting: Targeting = Targeting.NONE
var hit_condition: HitCondition = HitCondition.ALWAYS
var delivery: String
var element := ""
var pigment: String:
	get: return GameSession.ElementRules.PIGMENTS.get(element, effects[0] if effects else "")
var affinity := 0
var special := ""
var effects: Array[String] = []
var piercing: bool
var overrides := BehaviorParameters.new()
var secondary: GameplayBehavior
