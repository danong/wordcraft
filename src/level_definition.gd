class_name LevelDefinition
extends RefCounted

const STARTING_RACK_CAPACITY := 10
const ENEMY_KINDS := ["standard", "runner", "tank"]

class Wave:
	var count: int:
		get: return _count
	var interval: float:
		get: return _interval
	var hp_scale: float:
		get: return _hp_scale
	var speed_scale: float:
		get: return _speed_scale
	var _count: int
	var _interval: float
	var _kinds: PackedStringArray
	var _cutoffs: PackedFloat64Array
	var _hp_scale: float
	var _speed_scale: float
	var _armor_bonus: Dictionary

	func _init(enemy_count: int, spawn_interval: float, kinds: PackedStringArray,
			cutoffs: PackedFloat64Array, health_scale := 1.0, movement_scale := 1.0,
			armor_bonus := {}) -> void:
		_count = enemy_count
		_interval = spawn_interval
		_kinds = kinds.duplicate()
		_cutoffs = cutoffs.duplicate()
		_hp_scale = health_scale
		_speed_scale = movement_scale
		_armor_bonus = armor_bonus.duplicate()
		_armor_bonus.make_read_only()

	func is_valid() -> bool:
		if _count <= 0 or not is_finite(_interval) or _interval <= 0.0:
			return false
		if not is_finite(_hp_scale) or _hp_scale <= 0.0 or not is_finite(_speed_scale) or _speed_scale <= 0.0:
			return false
		if _kinds.is_empty() or _kinds.size() != _cutoffs.size() or _cutoffs[-1] != 1.0:
			return false
		var previous := 0.0
		var seen := {}
		for index: int in _kinds.size():
			var kind := _kinds[index]
			var cutoff := _cutoffs[index]
			if kind not in ENEMY_KINDS or seen.has(kind) or not is_finite(cutoff) or cutoff <= previous:
				return false
			seen[kind] = true
			previous = cutoff
		for kind: Variant in _armor_bonus:
			var bonus: Variant = _armor_bonus[kind]
			if kind not in ENEMY_KINDS or not (bonus is int or bonus is float) or not is_finite(float(bonus)) or bonus < 0:
				return false
		return true

	func enemy_kind(rng: RandomNumberGenerator) -> String:
		if _kinds.size() > 1:
			var roll := rng.randf()
			for index: int in range(_kinds.size() - 1):
				if roll < _cutoffs[index]:
					return _kinds[index]
		return _kinds[-1]

	func armor_bonus(kind: String) -> float:
		return float(_armor_bonus.get(kind, 0.0))

var size: Vector2i:
	get: return _bounds.size
var wave_count: int:
	get: return _waves.size()
var route_count: int:
	get: return _routes.size()
var initial_core: int:
	get: return _initial_core
var opening_letters: String:
	get: return _opening_letters
var seed: int:
	get: return _seed
var is_valid: bool:
	get: return not _waves.is_empty()

var _bounds: Rect2i
var _routes: Array[PackedVector2Array] = []
var _road: Dictionary[Vector2i, bool] = {}
var _waves: Array[Wave] = []
var _initial_core: int
var _opening_letters: String
var _seed: int

static func create(board_size: Vector2i, waypoints: Array[Array], waves: Array[Wave],
		core: int, letters: String, seed_value: int) -> LevelDefinition:
	var level := LevelDefinition.new(board_size, waypoints, waves, core, letters, seed_value)
	return level if level.is_valid else null

func _init(board_size: Vector2i, waypoints: Array[Array], waves: Array[Wave],
		core: int, letters: String, seed_value: int) -> void:
	if board_size.x <= 0 or board_size.y <= 0 or core <= 0 or waypoints.is_empty() or waves.is_empty():
		return
	if letters.length() > STARTING_RACK_CAPACITY:
		return
	for index: int in letters.length():
		var code := letters.unicode_at(index)
		if code < 65 or code > 90:
			return
	for wave: Wave in waves:
		if wave == null or not wave.is_valid():
			return
	var bounds := Rect2i(Vector2i.ZERO, board_size)
	for route: Array in waypoints:
		if route.size() < 2:
			return
		var previous: Variant = null
		for point: Variant in route:
			if not point is Vector2i or not bounds.has_point(point):
				return
			if previous != null and (point == previous or (point.x != previous.x and point.y != previous.y)):
				return
			previous = point

	_bounds = bounds
	_initial_core = core
	_opening_letters = letters
	_seed = seed_value
	for route: Array in waypoints:
		var cell: Vector2i = route[0]
		var points := PackedVector2Array([Vector2(cell)])
		_road[cell] = true
		for index: int in range(1, route.size()):
			var destination: Vector2i = route[index]
			var direction := (destination - cell).sign()
			while cell != destination:
				cell += direction
				points.append(Vector2(cell))
				_road[cell] = true
		_routes.append(points)
	_road.make_read_only()
	_routes.make_read_only()
	_waves.assign(waves)
	_waves.make_read_only()

func contains(cell: Vector2i) -> bool:
	return _bounds.has_point(cell)

func is_road(cell: Vector2i) -> bool:
	return _road.has(cell)

func route_at(index: int) -> PackedVector2Array:
	return _routes[index].duplicate()

func wave_at(index: int) -> Wave:
	return _waves[index]
