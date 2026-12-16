class_name GameplayBehavior
extends RefCounted

enum Trigger { PERIODIC, ON_HIT, ON_ATTACK, ON_KILL, ON_WAVE_CLEAR, PASSIVE }
enum Targeting { NONE, NEAREST_ENEMY, HIT_TARGET, NEARBY_ENEMIES, IMPACT_AREA, NEARBY_ALLIES, NEARBY_DEATH }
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

static func generate_coins(when: Trigger, amount: float, interval: float = 0.0,
		death_radius: float = 0.0) -> GameplayBehavior:
	var behavior := GameplayBehavior.new()
	behavior.trigger = when
	behavior.targeting = Targeting.NEARBY_DEATH if death_radius > 0.0 else Targeting.NONE
	behavior.effects = ["coins"]
	behavior.overrides.coin_amount = amount
	behavior.overrides.interval = interval
	behavior.overrides.radius = death_radius
	return behavior

static func support(effect: String, radius: float, bonus: float) -> GameplayBehavior:
	var behavior := GameplayBehavior.new()
	behavior.trigger = Trigger.PASSIVE
	behavior.targeting = Targeting.NEARBY_ALLIES
	behavior.effects = [effect]
	behavior.overrides.radius = radius
	behavior.overrides.intensity = bonus
	return behavior

func with_effects(resolved_effects: Array[String]) -> GameplayBehavior:
	var copy := GameplayBehavior.new()
	copy.trigger = trigger
	copy.targeting = targeting
	copy.hit_condition = hit_condition
	copy.delivery = delivery
	copy.effects = resolved_effects
	copy.piercing = piercing
	copy.overrides = overrides
	copy.secondary = secondary
	return copy

# Use the original specification so merged effects are compared as rows of the same behavior.
func semantic_id() -> String:
	return "%d/%d/%d/%s/%s/%s" % [trigger, targeting, hit_condition, delivery, str(piercing), ",".join(effects)]

func signature() -> Array:
	return [semantic_id(), overrides.signature(), [] if secondary == null else secondary.signature()]
