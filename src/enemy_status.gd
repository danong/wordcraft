class_name EnemyStatus
extends RefCounted

class PoisonStack:
	# Keep the catalog-era component precision for accumulation and expiry.
	var timing: Vector2
	var source: TowerInstance

class TickDamage:
	var amount: float
	var source: TowerInstance

const POISON_LIMIT := 5

var poison: float
var burn: float
var slow: float
var stun: float
var poison_stacks: Array[PoisonStack] = []
var burn_damage: float
var burn_source: TowerInstance

func apply_poison(duration: float, intensity: float, source: TowerInstance) -> void:
	if poison_stacks.size() == POISON_LIMIT:
		poison_stacks.pop_front()
	var stack := PoisonStack.new()
	stack.timing = Vector2(duration, intensity)
	stack.source = source
	poison_stacks.append(stack)
	poison = maxf(poison, duration)

func apply_burn(duration: float, intensity: float, source: TowerInstance) -> void:
	burn = maxf(burn, duration)
	if intensity > burn_damage:
		burn_damage = intensity
		burn_source = source

func tick_damage(dt: float) -> TickDamage:
	var result := TickDamage.new()
	poison = 0.0
	for index in range(poison_stacks.size() - 1, -1, -1):
		var stack := poison_stacks[index]
		var damage := stack.timing.y * minf(dt, stack.timing.x)
		result.amount += damage
		if damage > 0.0:
			result.source = stack.source
		stack.timing.x -= dt
		if stack.timing.x <= 0.0:
			poison_stacks.remove_at(index)
		else:
			poison = maxf(poison, stack.timing.x)
	var burn_tick := burn_damage * minf(dt, burn)
	if burn_tick > 0.0:
		result.source = burn_source
	result.amount += burn_tick * (1.35 if poison > 0.0 else 1.0)
	burn = maxf(0.0, burn - dt)
	if burn == 0.0:
		burn_damage = 0.0
		burn_source = null
	return result

func tick_control(dt: float) -> void:
	slow = maxf(0.0, slow - dt)
	stun = maxf(0.0, stun - dt)
