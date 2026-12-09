class_name Combat
extends RefCounted

class Enemy:
	extends RefCounted
	var position: Vector2 = Vector2.ZERO
	var hp: float = 1.0
	var max_hp: float = 1.0
	var kind: String = "runner"
	var poison: float = 0.0
	var burn: float = 0.0
	var slow: float = 0.0
	var stun: float = 0.0
	var speed: float = 1.0
	var route: PackedVector2Array = PackedVector2Array()
	var progress: float = 0.0
	var poison_stacks: Array[Vector2] = []
	var burn_damage: float = 0.0
	var armor: float = 0.0

class Attack:
	extends RefCounted
	var start: Vector2 = Vector2.ZERO
	var end: Vector2 = Vector2.ZERO
	var delivery: String = "projectile"
	var effect: String = "physical"
	var ttl: float = 0.2
	var radius: float = 0.0

const WAVE_COUNTS: Array[int] = [5, 7, 9, 11, 13, 15, 18, 21, 24, 28]
const ENEMY_BASE: Dictionary = {
	"standard": {"hp": 9.0, "speed": 1.3, "armor": 0.0},
	"runner": {"hp": 6.0, "speed": 2.0, "armor": 0.0},
	"tank": {"hp": 24.0, "speed": 0.62, "armor": 1.0}
}
const TUNING := {
	"projectile": [1.0, 0.95, 3.0, 0.0],
	"aura": [0.56, 0.78, 2.15, 0.0],
	"beam": [0.67, 1.14, 3.6, 0.0],
	"pulse": [0.63, 1.26, 2.8, 1.2],
}
const EFFECTS := ["physical", "poison", "burn", "slow", "knockback", "stun"]
const POISON_LIMIT := 5

var enemies: Array[Enemy] = []
var attacks: Array[Attack] = []
var wave: int = 0
var core: int = 20
var active: bool = false
var outcome: String = ""
var routes: Array[PackedVector2Array] = []
var _rng := RandomNumberGenerator.new()
var _spawn_remaining: int = 0
var _spawn_clock: float = 0.0
var _spawn_index: int = 0
var _spawn_interval: float = 0.8

func setup(new_routes: Array[PackedVector2Array], seed_value: int) -> void:
	routes = new_routes.filter(func(route: PackedVector2Array) -> bool: return route.size() >= 2)
	_rng.seed = seed_value
	enemies.clear()
	attacks.clear()
	wave = 0
	core = 20
	active = false
	outcome = ""
	_spawn_remaining = 0

static func compatible(effects: Array, delivery: String, modifier: String) -> bool:
	if effects.is_empty() or effects.size() > 2 or not TUNING.has(delivery):
		return false
	for effect: String in effects:
		if not EFFECTS.has(effect) or effects.count(effect) > 1:
			return false
	match modifier:
		"": return true
		"critical": return delivery == "projectile" and effects.has("physical")
		"pierce": return delivery == "projectile"
		"spread": return delivery == "projectile" and effects.has("poison")
		_: return false

static func stats(definition: Dictionary, bonuses: Dictionary) -> Dictionary:
	var budget := float(definition.get("score", 5))
	var effects: Array = definition.get("effects", ["physical"])
	var delivery: String = definition.get("delivery", "projectile")
	var modifier: String = definition.get("modifier", "")
	var tuning: Array = TUNING[delivery]
	var allocation := float(tuning[0]) * (0.74 if effects.size() == 2 else 1.0)
	if modifier in ["pierce", "spread"]:
		allocation *= 0.86
	var damage := (2.3 + 0.84 * budget) * allocation
	var reach := float(tuning[2]) + minf(0.65, budget * 0.032)
	if modifier == "critical":
		reach += 0.42
	var duration := 1.2 + minf(1.1, budget * 0.085)
	return {
		"damage": float(definition.get("damage", damage)) * (1.0 + float(bonuses.get("damage", 0.0))),
		"interval": float(definition.get("interval", tuning[1])),
		"range": float(definition.get("range", reach)) * (1.0 + float(bonuses.get("range", 0.0))),
		"radius": float(definition.get("radius", tuning[3])),
		"duration": float(definition.get("duration", duration)) * (1.0 + float(bonuses.get("duration", 0.0))),
		"intensity": damage * 0.56 / duration * (1.0 + float(bonuses.get("damage", 0.0))),
		"critical": clampf(float(definition.get("critical", 0.30 if modifier == "critical" else 0.0)) + float(bonuses.get("critical", 0.0)), 0.0, 1.0),
	}

func start_wave() -> void:
	if outcome != "" or active or routes.is_empty():
		return
	wave = mini(wave + 1, 10)
	_spawn_remaining = WAVE_COUNTS[wave - 1]
	_spawn_index = 0
	_spawn_clock = 0.0
	_spawn_interval = maxf(0.28, 0.92 - float(wave - 1) * 0.055)
	active = true

func step(dt: float, towers: Array[Dictionary]) -> void:
	if dt <= 0.0 or outcome != "":
		return
	var remaining_dt: float = minf(dt, 0.5)
	for attack in attacks:
		attack.ttl -= remaining_dt
	attacks = attacks.filter(func(a: Attack) -> bool: return a.ttl > 0.0)
	if active:
		_spawn_clock += remaining_dt
		while _spawn_remaining > 0 and _spawn_clock >= _spawn_interval:
			_spawn_clock -= _spawn_interval
			_spawn_enemy()
		for tower in towers:
			_process_tower(tower, remaining_dt)
	for enemy in enemies.duplicate():
		_tick_enemy(enemy, remaining_dt)
	if core <= 0:
		core = 0
		active = false
		outcome = "lost"
	elif active and _spawn_remaining == 0 and enemies.is_empty():
		active = false
		if wave >= 10:
			outcome = "won"

func _spawn_enemy() -> void:
	if routes.is_empty():
		return
	var route: PackedVector2Array = routes[_spawn_index % routes.size()]
	_spawn_index += 1
	_spawn_remaining -= 1
	var kind := "standard"
	if wave >= 2:
		var roll := _rng.randf()
		if wave >= 5 and roll < 0.18:
			kind = "tank"
		elif roll < minf(0.5, 0.12 + float(wave) * 0.035):
			kind = "runner"
	var base: Dictionary = ENEMY_BASE[kind]
	var enemy := Enemy.new()
	enemy.kind = kind
	enemy.route = route
	enemy.position = route[0]
	enemy.max_hp = float(base.hp) * (1.0 + float(wave - 1) * 0.23 + 0.32 * maxf(0.0, float(wave - 6)))
	enemy.hp = enemy.max_hp
	enemy.speed = float(base.speed) * (1.0 + float(wave - 1) * 0.025)
	enemy.armor = float(base.armor) + (1.0 if kind == "tank" and wave >= 8 else 0.0)
	enemies.append(enemy)

func _process_tower(tower: Dictionary, dt: float) -> void:
	var cooldown := maxf(0.0, float(tower["cooldown"]) - dt)
	tower["cooldown"] = cooldown
	if cooldown > 0.0 or enemies.is_empty():
		return
	var definition: Dictionary = tower["definition"]
	var computed := stats(definition, tower["bonuses"])
	var origin := Vector2(tower["cell"])
	var reach: float = computed["range"]
	var target: Enemy
	var best := INF
	for enemy: Enemy in enemies:
		var distance := origin.distance_to(enemy.position)
		if distance <= reach and distance < best:
			target = enemy
			best = distance
	if target == null:
		return
	var delivery: String = definition.get("delivery", "projectile")
	var modifier: String = definition.get("modifier", "")
	var effects: Array = definition.get("effects", ["physical"])
	var radius: float = computed["radius"]
	var hit_targets: Array[Enemy] = []
	var visual := Attack.new()
	visual.start = origin
	visual.end = target.position
	visual.delivery = delivery
	visual.effect = effects[0]
	visual.ttl = 0.19
	match delivery:
		"aura", "pulse":
			visual.start = origin if delivery == "aura" else target.position
			visual.radius = reach if delivery == "aura" else radius
			for enemy: Enemy in enemies:
				if visual.start.distance_to(enemy.position) <= visual.radius:
					hit_targets.append(enemy)
		"beam":
			visual.end = origin + origin.direction_to(target.position) * reach
			for enemy: Enemy in enemies:
				if Geometry2D.get_closest_point_to_segment(enemy.position, origin, visual.end).distance_to(enemy.position) <= 0.31:
					hit_targets.append(enemy)
		_:
			hit_targets.append(target)
			if modifier == "pierce":
				visual.end = origin + origin.direction_to(target.position) * reach
				for enemy: Enemy in enemies:
					if enemy != target and hit_targets.size() < 3 and Geometry2D.get_closest_point_to_segment(enemy.position, target.position, visual.end).distance_to(enemy.position) <= 0.32:
						hit_targets.append(enemy)
	var damage: float = computed["damage"]
	if effects.has("physical") and float(computed["critical"]) > 0.0 and _rng.randf() < float(computed["critical"]):
		damage *= 1.8
	var was_poisoned := target.poison > 0.0
	for hit: Enemy in hit_targets:
		_apply_effects(hit, effects, damage, computed)
	if modifier == "spread" and was_poisoned:
		for enemy: Enemy in enemies:
			if enemy != target and enemy.position.distance_to(target.position) <= 1.25:
				_apply_poison(enemy, float(computed["duration"]), float(computed["intensity"]) * 0.55)
		visual.start = target.position
		visual.radius = 1.25
	if not hit_targets.is_empty():
		attacks.append(visual)
	tower["cooldown"] = maxf(0.12, float(computed["interval"]))

func _apply_effects(enemy: Enemy, effects: Array, damage: float, computed: Dictionary) -> void:
	var duration: float = computed["duration"]
	var intensity: float = computed["intensity"]
	for effect: String in effects:
		match effect:
			"physical":
				_damage(enemy, _impact_damage(enemy, damage, effects), true)
			"poison":
				_apply_poison(enemy, duration, intensity)
			"burn":
				enemy.burn = maxf(enemy.burn, duration)
				enemy.burn_damage = maxf(enemy.burn_damage, intensity * 1.7)
			"slow":
				enemy.slow = maxf(enemy.slow, duration * 0.85)
			"stun":
				enemy.stun = maxf(enemy.stun, minf(duration * 0.27, 0.75))
			"knockback":
				enemy.progress = maxf(0.0, enemy.progress - minf(1.15, 0.20 + 0.13 * damage))
				_sync_position(enemy)
	if not effects.has("physical") and not effects.has("poison") and not effects.has("burn"):
		_damage(enemy, damage * 0.58, true)

func _impact_damage(enemy: Enemy, damage: float, effects: Array) -> float:
	return damage * 1.30 if enemy.slow > 0.0 and not effects.has("slow") else damage

func _apply_poison(enemy: Enemy, duration: float, intensity: float) -> void:
	if enemy.poison_stacks.size() == POISON_LIMIT:
		enemy.poison_stacks.pop_front()
	enemy.poison_stacks.append(Vector2(duration, intensity))
	enemy.poison = maxf(enemy.poison, duration)

func _damage(enemy: Enemy, amount: float, physical: bool = false) -> void:
	enemy.hp -= maxf(0.5, amount - enemy.armor) if physical else amount
	if enemy.hp <= 0.0:
		enemies.erase(enemy)

func _tick_enemy(enemy: Enemy, dt: float) -> void:
	if not enemies.has(enemy):
		return
	var poison_damage := 0.0
	enemy.poison = 0.0
	for index: int in range(enemy.poison_stacks.size() - 1, -1, -1):
		var stack := enemy.poison_stacks[index]
		poison_damage += stack.y * minf(dt, stack.x)
		stack.x -= dt
		if stack.x <= 0.0:
			enemy.poison_stacks.remove_at(index)
		else:
			enemy.poison_stacks[index] = stack
			enemy.poison = maxf(enemy.poison, stack.x)
	var burn_damage := enemy.burn_damage * minf(dt, enemy.burn)
	enemy.burn = maxf(0.0, enemy.burn - dt)
	if enemy.burn == 0.0:
		enemy.burn_damage = 0.0
	_damage(enemy, poison_damage + _burn_with_poison(enemy, burn_damage))
	if enemy.hp <= 0.0:
		return
	enemy.slow = maxf(0.0, enemy.slow - dt)
	enemy.stun = maxf(0.0, enemy.stun - dt)
	if enemy.stun > 0.0:
		return
	enemy.progress += enemy.speed * (0.52 if enemy.slow > 0.0 else 1.0) * dt
	if enemy.progress >= enemy.route.size() - 1:
		enemies.erase(enemy)
		core = maxi(0, core - 1)
	else:
		_sync_position(enemy)

func _burn_with_poison(enemy: Enemy, damage: float) -> float:
	return damage * 1.35 if enemy.poison > 0.0 else damage

func _sync_position(enemy: Enemy) -> void:
	var index := floori(enemy.progress)
	enemy.position = enemy.route[index].lerp(enemy.route[index + 1], enemy.progress - index)
