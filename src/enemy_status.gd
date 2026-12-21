class_name EnemyStatus
extends RefCounted
const State := preload("res://src/elemental_state.gd")

class PoisonStack:
	# Keep the catalog-era component precision for accumulation and expiry.
	var timing: Vector2
	var source: TowerInstance

class TickDamage:
	var amount: float
	var source: TowerInstance

const POISON_LIMIT := 5
const POISON_BURN_BONUS := 0.35
const OIL_BURN_BONUS := 0.6
const FREEZE_DAMAGE_BONUS := 0.5
const VULNERABILITY_BONUS := 0.25
const SUNDER_ARMOR := 1.0
const SLOW_SPEED_PENALTY := 0.48
const CONTAGION_INTERVAL := 0.5
const CONTAGION_RADIUS := 1.25
const CONTAGION_DURATION_LIMIT := 1.5
const CONTAGION_INTENSITY_FACTOR := 0.65

var elemental: State

static func freeze_duration(duration: float) -> float:
	return minf(duration * 0.4, 0.85)


var poison: float
var burn: float
var slow: float
var stun: float
var chill: float
var freeze: float
var wet: float
var oil: float
var bleed: float
var vulnerability: float
var sunder: float
var root: float
var contagion: float
var contagion_clock: float
var volatile_time: float
var volatile_damage: float
var volatile_source: TowerInstance
var bleed_damage: float
var bleed_source: TowerInstance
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

func apply_chill(duration: float, duration_scale := 1.0) -> void:
	if freeze > 0.0:
		return
	if chill > 0.0:
		freeze = freeze_duration(duration / duration_scale) * duration_scale
		chill = 0.0
	else:
		chill = duration

func apply_bleed(duration: float, intensity: float, source: TowerInstance) -> void:
	bleed = maxf(bleed, duration)
	if intensity > bleed_damage:
		bleed_damage = intensity
		bleed_source = source

func apply_volatile(duration: float, damage: float, source: TowerInstance) -> void:
	volatile_time = maxf(volatile_time, duration)
	if damage > volatile_damage:
		volatile_damage = damage
		volatile_source = source

func tick_damage(dt: float) -> TickDamage:
	if poison_stacks.is_empty() and burn == 0.0 and bleed == 0.0:
		return null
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
	var bleed_tick := bleed_damage * minf(dt, bleed)
	if bleed_tick > 0.0:
		result.source = bleed_source
	result.amount += bleed_tick
	bleed = maxf(0.0, bleed - dt)
	if bleed == 0.0:
		bleed_damage = 0.0
		bleed_source = null
	var burn_tick := burn_damage * minf(dt, burn)
	if burn_tick > 0.0:
		result.source = burn_source
	result.amount += burn_tick * (1.0 + POISON_BURN_BONUS if poison > 0.0 else 1.0) \
		* (1.0 + OIL_BURN_BONUS if oil > 0.0 else 1.0)
	burn = maxf(0.0, burn - dt)
	if burn == 0.0:
		burn_damage = 0.0
		burn_source = null
	return result

func clear_element() -> void:
	slow = 0
	wet = 0
	sunder = 0
	chill = 0
	stun = 0
	burn = 0
	burn_damage = 0
	burn_source = null
	poison_stacks.clear()
	poison = 0

func tick_control(dt: float) -> void:
	if elemental != null:
		var active := elemental.element != ""
		elemental.tick(dt)
		if active and elemental.element == "":
			clear_element()
	slow = maxf(0.0, slow - dt)
	stun = maxf(0.0, stun - dt)
	chill = maxf(0.0, chill - dt)
	freeze = maxf(0.0, freeze - dt)
	wet = maxf(0.0, wet - dt)
	oil = maxf(0.0, oil - dt)
	vulnerability = maxf(0.0, vulnerability - dt)
	sunder = maxf(0.0, sunder - dt)
	root = maxf(0.0, root - dt)
	contagion = maxf(0.0, contagion - dt)
	contagion_clock = maxf(0.0, contagion_clock - dt)
	volatile_time = maxf(0.0, volatile_time - dt)
	if volatile_time == 0.0:
		volatile_damage = 0.0
		volatile_source = null
