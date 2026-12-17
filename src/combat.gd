class_name Combat
extends RefCounted

signal reacted(event: Reaction)
signal impact(enemy: Enemy, fraction: float, critical: bool, effect: String)
signal launched(visual: Attack)
signal fired(cell: Vector2i, effect: String)

class Reaction:
	var id: String
	var origin: Vector2
	var previous: String
	var incoming: String
	var special: String
	var targets := PackedVector2Array()
	var field: GroundField

class Contribution:
	var damage := 0.0
	var hits := 0
	var kills := 0
	var coins := 0

class WaveReport:
	var towers: Dictionary[TowerInstance, Contribution] = {}
	var leaks: Array[int] = []
	var progress: Array[float] = []
	var leader: TowerInstance
	var weakest := -1
	var total := 0.0

	func finish() -> void:
		for index in leaks.size():
			if weakest < 0 or leaks[index] > leaks[weakest] or (
					leaks[index] == leaks[weakest] and progress[index] > progress[weakest]):
				weakest = index
		for tower in towers:
			total += towers[tower].damage
			if towers[tower].damage > 0 and (leader == null or towers[tower].damage > towers[leader].damage):
				leader = tower

# Presentation only. A restored build has no previous-wave data.
var report: WaveReport

class Enemy:
	var lane := 0
	var position: Vector2 = Vector2.ZERO
	var hp: float = 1.0
	var max_hp: float = 1.0
	var kind: String = "runner"
	var status := EnemyStatus.new()
	var speed: float = 1.0
	var route: PackedVector2Array = PackedVector2Array()
	var progress: float = 0.0
	var armor: float = 0.0

	func sync_position() -> void:
		var index := floori(progress)
		position = route[index].lerp(route[index + 1], progress - index)

class Attack:
	extends RefCounted
	var element := ""
	var start: Vector2 = Vector2.ZERO
	var end: Vector2 = Vector2.ZERO
	var delivery: String = "projectile"
	var effect: String = "physical"
	var sequence := 0
	var ttl: float = 0.2
	var radius: float = 0.0

class GroundField:
	var reaction := ""
	var critical := false
	var position: Vector2
	var resolved: ResolvedBehavior
	var source: TowerInstance
	var damage: float
	var clock: float
	var pulses: int = FIELD_PULSES

class DeathBlast:
	var position: Vector2
	var source: TowerInstance
	var damage: float

const Values := preload("res://src/snapshot_values.gd")

const FIELD_LIMIT := 64
const FIELD_PULSES := 4
const FIELD_INTERVAL := 0.45
const DEATH_RADIUS := 1.2
const ENEMY_BASE: Dictionary = {
	"standard": {"hp": 9.0, "speed": 1.3, "armor": 0.0},
	"runner": {"hp": 6.0, "speed": 2.0, "armor": 0.0},
	"tank": {"hp": 24.0, "speed": 0.62, "armor": 1.0}
}
var enemies: Array[Enemy] = []
var attacks: Array[Attack] = []
var fields: Array[GroundField] = []
var _death_blasts: Array[DeathBlast] = []
var events: Array[GameplayEvent] = []
var producer_limit := -1
var pool_limit := -1
var limited := false
var _paid: Dictionary[TowerInstance, int] = {}
var _distributed := 0
var coins_earned: int = 0
var _coin_remainders: Dictionary[TowerInstance, float] = {}
var wave: int = 0
var core: int = 0
var active: bool = false
var outcome: String = ""
var _routes: Array[PackedVector2Array] = []
var _rng := RandomNumberGenerator.new()
var _spawn_remaining: int = 0
var _spawn_clock: float = 0.0
var _spawn_index: int = 0
var _waves: Array[LevelDefinition.Wave] = []
var _current_wave: LevelDefinition.Wave

func setup(new_routes: Array[PackedVector2Array], seed_value: int,
		waves: Array[LevelDefinition.Wave], initial_core: int) -> void:
	_routes = new_routes.filter(func(route: PackedVector2Array) -> bool: return route.size() >= 2)
	_waves.assign(waves)
	_current_wave = null
	_rng.seed = seed_value
	enemies.clear()
	attacks.clear()
	fields.clear()
	_death_blasts.clear()
	events.clear()
	coins_earned = 0
	_coin_remainders.clear()
	report = null
	wave = 0
	core = initial_core
	active = false
	outcome = ""
	_spawn_remaining = 0

func start_wave(towers: Array[TowerInstance] = []) -> void:
	if outcome != "" or active or _routes.is_empty() or wave >= _waves.size():
		return
	report = WaveReport.new()
	for tower in towers:
		report.towers[tower] = Contribution.new()
	for route in _routes:
		report.progress.append(0.0)
		report.leaks.append(0)
	_paid.clear()
	_distributed = 0
	limited = false
	_current_wave = _waves[wave]
	wave += 1
	_spawn_remaining = _current_wave.count
	_spawn_index = 0
	_spawn_clock = 0.0
	active = true

func step(dt: float, towers: Array[TowerInstance]) -> void:
	events.clear()
	if dt <= 0.0 or outcome != "":
		return
	var remaining_dt: float = minf(dt, 0.5)
	for attack in attacks:
		attack.ttl -= remaining_dt
	attacks = attacks.filter(func(a: Attack) -> bool: return a.ttl > 0.0)
	if active:
		_spawn_clock += remaining_dt
		while _spawn_remaining > 0 and _spawn_clock >= _current_wave.interval:
			_spawn_clock -= _current_wave.interval
			_spawn_enemy()
		for tower in towers:
			BehaviorExecution.tick(self, tower, remaining_dt, _rng)
			_flush_death_blasts()
		_tick_fields(remaining_dt)
	_flush_death_blasts()
	_spread_poison()
	for enemy in enemies.duplicate():
		if enemies.has(enemy):
			_tick_enemy(enemy, remaining_dt)
			_flush_death_blasts()
	if core <= 0:
		core = 0
		active = false
		fields.clear()
		outcome = "lost"
	elif active and _spawn_remaining == 0 and enemies.is_empty():
		active = false
		fields.clear()
		events.append(GameplayEvent.new(GameplayEvent.Kind.WAVE_CLEAR, wave))
		if wave == _waves.size():
			outcome = "won"
	for event in events:
		if report != null and report.towers.has(event.source):
			if event.kind == GameplayEvent.Kind.HIT:
				report.towers[event.source].hits += 1
			elif event.kind == GameplayEvent.Kind.KILL:
				report.towers[event.source].kills += 1
		BehaviorExecution.dispatch_event(self, event, towers)
	if report != null and not active:
		report.finish()

func award_coins(source: TowerInstance, amount: float) -> void:
	if amount <= 0.0:
		return
	var accrued: float = _coin_remainders.get(source, 0.0) + amount
	var payout := floori(accrued + 0.000001)
	_coin_remainders[source] = maxf(0.0, accrued - payout)
	if payout == 0:
		return
	var requested := payout
	var paid: int = _paid.get(source, 0)
	if producer_limit >= 0:
		payout = mini(payout, producer_limit - paid)
	if pool_limit >= 0:
		payout = mini(payout, pool_limit - _distributed)
	limited = limited or payout < requested
	if payout <= 0:
		return
	_paid[source] = paid + payout
	_distributed += payout
	if report != null and report.towers.has(source):
		report.towers[source].coins += payout
	coins_earned += payout
	var origin := Vector2(source.cell)
	add_visual(origin, origin, "coins", "+%d" % payout)
	attacks.back().ttl = 0.85

func _spawn_enemy() -> void:
	var route := _routes[_spawn_index % _routes.size()]
	_spawn_index += 1
	_spawn_remaining -= 1
	var kind := _current_wave.enemy_kind(_rng)
	var base: Dictionary = ENEMY_BASE[kind]
	var enemy := Enemy.new()
	enemy.kind = kind
	enemy.lane = (_spawn_index - 1) % _routes.size()
	enemy.route = route
	enemy.position = route[0]
	enemy.max_hp = float(base.hp) * _current_wave.hp_scale
	enemy.hp = enemy.max_hp
	enemy.speed = float(base.speed) * _current_wave.speed_scale
	enemy.armor = float(base.armor) + _current_wave.armor_bonus(kind)
	enemies.append(enemy)

func add_visual(origin: Vector2, endpoint: Vector2, delivery: String, effect: String,
		radius: float = 0.0, sequence := 0) -> void:
	var visual := Attack.new()
	visual.start = origin
	visual.end = endpoint
	visual.delivery = delivery
	visual.effect = effect
	visual.radius = radius
	visual.sequence = sequence
	show_attack(visual)

func show_attack(visual: Attack) -> void:
	attacks.append(visual)
	launched.emit(visual)

func add_field(position: Vector2, resolved: ResolvedBehavior, source: TowerInstance, damage: float, critical := false) -> void:
	if fields.size() >= FIELD_LIMIT:
		fields.pop_front()
	var field := GroundField.new()
	field.position = position
	field.resolved = resolved
	field.source = source
	field.damage = damage
	field.critical = critical
	fields.append(field)

func _tick_fields(dt: float) -> void:
	# Field pulses can kill enemies, but cannot add or remove fields.
	var index := 0
	while index < fields.size():
		var field := fields[index]
		field.clock -= dt
		while field.clock <= 0.0 and field.pulses > 0:
			field.pulses -= 1
			field.clock += FIELD_INTERVAL
			BehaviorExecution.pulse_field(self, field)
			_flush_death_blasts()
		if field.pulses == 0:
			fields.remove_at(index)
		else:
			index += 1

func _spread_poison() -> void:
	var carriers: Array[Enemy] = []
	for enemy in enemies:
		var status := enemy.status
		if status.contagion > 0.0 and status.contagion_clock <= 0.0 and not status.poison_stacks.is_empty():
			carriers.append(enemy)
	for enemy in carriers:
		var status := enemy.status
		status.contagion_clock = EnemyStatus.CONTAGION_INTERVAL
		var closest: Enemy
		var best := EnemyStatus.CONTAGION_RADIUS
		for neighbor in enemies:
			if neighbor == enemy or neighbor.status.poison > 0.0:
				continue
			var distance := enemy.position.distance_to(neighbor.position)
			if distance < best:
				best = distance
				closest = neighbor
		if closest != null:
			var stack := status.poison_stacks.back() as EnemyStatus.PoisonStack
			closest.status.apply_poison(minf(EnemyStatus.CONTAGION_DURATION_LIMIT, stack.timing.x),
				stack.timing.y * EnemyStatus.CONTAGION_INTENSITY_FACTOR, stack.source)
			add_visual(enemy.position, closest.position, "chain", "poison")

func damage_enemy(enemy: Enemy, amount: float, source: TowerInstance, effect := "physical",
		physical := false, critical := false, allow_death_blast := true) -> void:
	if amount <= 0.0 or not enemies.has(enemy):
		return
	var status := enemy.status
	if status.vulnerability > 0.0:
		amount *= 1.0 + EnemyStatus.VULNERABILITY_BONUS
	if physical:
		if status.freeze > 0.0:
			amount *= 1.0 + EnemyStatus.FREEZE_DAMAGE_BONUS
		var armor := maxf(0.0, enemy.armor - (EnemyStatus.SUNDER_ARMOR if status.sunder > 0.0 else 0.0))
		amount = maxf(0.5, amount - armor)
	if report != null and report.towers.has(source):
		report.towers[source].damage += minf(enemy.hp, amount)
	var fraction := minf(enemy.hp, amount) / enemy.max_hp
	enemy.hp -= amount
	impact.emit(enemy, fraction, critical, effect)
	if enemy.hp > 0.0:
		return
	enemies.erase(enemy)
	events.append(GameplayEvent.new(GameplayEvent.Kind.KILL, wave, source, enemy))
	if allow_death_blast and status.volatile_time > 0.0:
		var blast := DeathBlast.new()
		blast.position = enemy.position
		blast.damage = status.volatile_damage
		blast.source = status.volatile_source
		_death_blasts.append(blast)

func _flush_death_blasts() -> void:
	for blast in _death_blasts:
		add_visual(blast.position, blast.position, "splash", "volatile", DEATH_RADIUS)
		for enemy in enemies.duplicate():
			if enemy.position.distance_to(blast.position) <= DEATH_RADIUS:
				damage_enemy(enemy, blast.damage, blast.source, "volatile", false, false, false)
	_death_blasts.clear()

func _tick_enemy(enemy: Enemy, dt: float) -> void:
	var damage := enemy.status.tick_damage(dt)
	if damage != null:
		damage_enemy(enemy, damage.amount, damage.source, "tick")
	if enemy.hp <= 0.0:
		return
	enemy.status.tick_control(dt)
	if enemy.status.stun > 0.0 or enemy.status.freeze > 0.0 or enemy.status.root > 0.0:
		return
	enemy.progress += enemy.speed * (1.0 - EnemyStatus.SLOW_SPEED_PENALTY if enemy.status.slow > 0.0 or enemy.status.chill > 0.0 else 1.0) * dt
	if report != null:
		report.progress[enemy.lane] = maxf(report.progress[enemy.lane], minf(1.0, enemy.progress / (enemy.route.size() - 1)))
	if enemy.progress >= enemy.route.size() - 1:
		if report != null:
			report.leaks[enemy.lane] += 1
		enemies.erase(enemy)
		core = maxi(0, core - 1)
	else:
		enemy.sync_position()

func build_snapshot(towers: Array[TowerInstance]) -> Dictionary:
	var remainders: Array[String] = []
	for tower: TowerInstance in towers:
		remainders.append(Values.encode_float(_coin_remainders.get(tower, 0.0)))
	return {"wave": wave, "core": core, "earned": coins_earned,
		"rng": str(_rng.state), "remainders": remainders}

func restore_build(data: Variant, towers: Array[TowerInstance]) -> bool:
	if not data is Dictionary or not Values.integer(data.get("wave"), 0, _waves.size() - 1) \
			or not Values.integer(data.get("core"), 1, core) \
			or not Values.integer(data.get("earned"), 0, 9007199254740991) \
			or not Values.int64_string(data.get("rng")):
		return false
	var remainders: Variant = data.get("remainders")
	if not remainders is Array or remainders.size() != towers.size():
		return false
	var decoded: Array = remainders.map(Values.decode_float)
	for remainder: float in decoded:
		if not Values.number(remainder, 0.0, 1.0) or remainder >= 1.0:
			return false
	for index: int in towers.size():
		if decoded[index] > 0.0:
			_coin_remainders[towers[index]] = decoded[index]
	wave = int(data.wave)
	core = int(data.core)
	coins_earned = int(data.earned)
	_rng.state = data.rng.to_int()
	return true
