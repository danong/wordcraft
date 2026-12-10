class_name GameplayBehavior
extends RefCounted

enum Trigger { PERIODIC, ON_HIT }
enum Targeting { NONE, NEAREST_ENEMY, HIT_TARGET, NEARBY_ENEMIES }
enum HitCondition { ALWAYS, PRIMARY_ALREADY_POISONED }

var trigger: Trigger = Trigger.PERIODIC
var targeting: Targeting = Targeting.NONE
var hit_condition: HitCondition = HitCondition.ALWAYS
var delivery: String
var effects: Array[String] = []
var modifier: String
var overrides := BehaviorParameters.new()
var secondary: GameplayBehavior
