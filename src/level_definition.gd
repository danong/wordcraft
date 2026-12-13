class_name LevelDefinition
extends RefCounted

const Values := preload("res://src/snapshot_values.gd")

const STARTING_RACK_CAPACITY := 10
const ENEMY_KINDS := ["standard", "runner", "tank"]

enum Terrain { OUTSIDE, ROAD, ORDINARY, BLOCKED, DMG, BURN, PSN, RNG, SPD, GOLD }

const ENHANCEMENTS: Array[Terrain] = [
	Terrain.DMG, Terrain.BURN, Terrain.PSN, Terrain.RNG, Terrain.SPD, Terrain.GOLD,
]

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

	func snapshot() -> Dictionary:
		var armor := {}
		for kind: String in _armor_bonus:
			armor[kind] = Values.encode_float(_armor_bonus[kind])
		return {
			"count": _count, "interval": Values.encode_float(_interval), "kinds": Array(_kinds),
			"cutoffs": Array(_cutoffs).map(Values.encode_float),
			"hp_scale": Values.encode_float(_hp_scale), "speed_scale": Values.encode_float(_speed_scale),
			"armor_bonus": armor,
		}

	static func from_snapshot(data: Variant) -> Wave:
		if not data is Dictionary or not Values.integer(data.get("count"), 1, 10000):
			return null
		var interval := Values.decode_float(data.get("interval"))
		var hp_scale := Values.decode_float(data.get("hp_scale"))
		var speed_scale := Values.decode_float(data.get("speed_scale"))
		for value: float in [interval, hp_scale, speed_scale]:
			if not Values.number(value, 0.0001, 10000):
				return null
		var kinds: Variant = data.get("kinds")
		var cutoffs: Variant = data.get("cutoffs")
		var armor: Variant = data.get("armor_bonus")
		if not kinds is Array or not cutoffs is Array or not armor is Dictionary:
			return null
		if kinds.size() > ENEMY_KINDS.size() or cutoffs.size() != kinds.size():
			return null
		for kind: Variant in kinds:
			if kind not in ENEMY_KINDS:
				return null
		var decoded_cutoffs := PackedFloat64Array(cutoffs.map(Values.decode_float))
		var decoded_armor := {}
		for kind: Variant in armor:
			var bonus := Values.decode_float(armor[kind])
			if kind not in ENEMY_KINDS or not Values.number(bonus, 0.0, 10000.0):
				return null
			decoded_armor[kind] = bonus
		var wave := Wave.new(int(data.count), interval, PackedStringArray(kinds),
			decoded_cutoffs, hp_scale, speed_scale, decoded_armor)
		return wave if wave.is_valid() else null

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
var rack_seed: int:
	get: return _rack_seed
var combat_seed: int:
	get: return _combat_seed
var seed_word: String:
	get: return _seed_word
var is_valid: bool:
	get: return not _waves.is_empty()

var _bounds: Rect2i
var _routes: Array[PackedVector2Array] = []
var _terrain: Dictionary[Vector2i, Terrain] = {}
var _waves: Array[Wave] = []
var balance: CampaignBalance:
	get: return _balance
var _balance: CampaignBalance
var _initial_core: int
var _opening_letters: String
var _seed: int
var _rack_seed: int
var _combat_seed: int
var _seed_word: String

static func create(board_size: Vector2i, waypoints: Array[Array], waves: Array[Wave],
		core: int, letters: String, seed_value: int, terrain: Dictionary[Vector2i, Terrain] = {},
		rack_seed_value := -1, combat_seed_value := -1, word_seed := "", rules: CampaignBalance = null) -> LevelDefinition:
	var level := LevelDefinition.new(board_size, waypoints, waves, core, letters, seed_value,
		terrain, rack_seed_value, combat_seed_value, word_seed, rules)
	return level if level.is_valid else null

func _init(board_size: Vector2i, waypoints: Array[Array], waves: Array[Wave],
		core: int, letters: String, seed_value: int, terrain: Dictionary[Vector2i, Terrain] = {},
		rack_seed_value := -1, combat_seed_value := -1, word_seed := "", rules: CampaignBalance = null) -> void:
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
	_balance = rules if rules != null else CampaignBalance.new()
	_initial_core = core
	_opening_letters = letters
	_seed = seed_value
	_rack_seed = seed_value if rack_seed_value == -1 else rack_seed_value
	_combat_seed = seed_value if combat_seed_value == -1 else combat_seed_value
	_seed_word = word_seed
	for route: Array in waypoints:
		var cell: Vector2i = route[0]
		var points := PackedVector2Array([Vector2(cell)])
		_terrain[cell] = Terrain.ROAD
		for index: int in range(1, route.size()):
			var destination: Vector2i = route[index]
			var direction := (destination - cell).sign()
			while cell != destination:
				cell += direction
				points.append(Vector2(cell))
				_terrain[cell] = Terrain.ROAD
		_routes.append(points)
	for cell: Vector2i in terrain:
		var tile := terrain[cell]
		if not bounds.has_point(cell) or _terrain.has(cell) or (tile != Terrain.BLOCKED and tile not in ENHANCEMENTS):
			return
		_terrain[cell] = tile
	_terrain.make_read_only()
	_routes.make_read_only()
	_waves.assign(waves)
	_waves.make_read_only()

func contains(cell: Vector2i) -> bool:
	return _bounds.has_point(cell)

func is_road(cell: Vector2i) -> bool:
	return terrain_at(cell) == Terrain.ROAD

func terrain_at(cell: Vector2i) -> Terrain:
	if not contains(cell):
		return Terrain.OUTSIDE
	return _terrain.get(cell, Terrain.ORDINARY)

func is_buildable(cell: Vector2i) -> bool:
	var tile := terrain_at(cell)
	return tile == Terrain.ORDINARY or tile in ENHANCEMENTS

func route_at(index: int) -> PackedVector2Array:
	return _routes[index].duplicate()

func wave_at(index: int) -> Wave:
	return _waves[index]


static func terrain_label(tile: Terrain) -> String:
	return "%s ×2" % Terrain.find_key(tile) if tile in ENHANCEMENTS else ""


func snapshot() -> Dictionary:
	var routes: Array[Array] = []
	for route: PackedVector2Array in _routes:
		var points: Array = []
		for point: Vector2 in route:
			points.append([int(point.x), int(point.y)])
		routes.append(points)
	var terrain: Array = []
	for cell: Vector2i in _terrain:
		if _terrain[cell] != Terrain.ROAD:
			terrain.append([[cell.x, cell.y], _terrain[cell]])
	var waves: Array = []
	for wave: Wave in _waves:
		waves.append(wave.snapshot())
	return {
		"size": [size.x, size.y], "routes": routes, "terrain": terrain, "waves": waves,
		"balance": balance.spec, "core": initial_core, "opening_letters": opening_letters, "seed_word": seed_word,
		"seed": str(seed), "rack_seed": str(rack_seed), "combat_seed": str(combat_seed),
	}

static func from_snapshot(data: Variant) -> LevelDefinition:
	if not data is Dictionary:
		return null
	var dimensions: Variant = data.get("size")
	if not Values.cell(dimensions, Vector2i(65, 65)) or dimensions[0] < 1 or dimensions[1] < 1:
		return null
	var board_size := Vector2i(int(dimensions[0]), int(dimensions[1]))
	if not Values.integer(data.get("core"), 1, 10000) or not Values.letters(data.get("opening_letters"), STARTING_RACK_CAPACITY):
		return null
	if not Values.letters(data.get("seed_word"), STARTING_RACK_CAPACITY) 			or (not data.seed_word.is_empty() and data.seed_word.length() < 3):
		return null
	for key: String in ["seed", "rack_seed", "combat_seed"]:
		if not Values.int64_string(data.get(key)):
			return null
	var routes: Array[Array] = []
	var raw_routes: Variant = data.get("routes")
	if not raw_routes is Array or raw_routes.is_empty() or raw_routes.size() > 16:
		return null
	for raw: Variant in raw_routes:
		if not raw is Array or raw.size() < 2 or raw.size() > board_size.x * board_size.y:
			return null
		var route: Array[Vector2i] = []
		for point: Variant in raw:
			if not Values.cell(point, board_size):
				return null
			var cell := Vector2i(int(point[0]), int(point[1]))
			if not route.is_empty() and (cell - route.back()).length_squared() != 1:
				return null
			route.append(cell)
		routes.append(route)
	var terrain: Dictionary[Vector2i, Terrain] = {}
	var raw_terrain: Variant = data.get("terrain")
	if not raw_terrain is Array or raw_terrain.size() > board_size.x * board_size.y:
		return null
	for tile: Variant in raw_terrain:
		if not tile is Array or tile.size() != 2 or not Values.cell(tile[0], board_size) 				or not Values.integer(tile[1], Terrain.BLOCKED, Terrain.GOLD):
			return null
		var cell := Vector2i(int(tile[0][0]), int(tile[0][1]))
		if terrain.has(cell):
			return null
		terrain[cell] = int(tile[1]) as Terrain
	var waves: Array[Wave] = []
	var raw_waves: Variant = data.get("waves")
	if not raw_waves is Array or raw_waves.is_empty() or raw_waves.size() > 100:
		return null
	for raw: Variant in raw_waves:
		var wave := Wave.from_snapshot(raw)
		if wave == null:
			return null
		waves.append(wave)
	var rules := CampaignBalance.parse(data.get("balance", CampaignBalance.ORIGINAL))
	if rules == null:
		return null
	return create(board_size, routes, waves, int(data.core), data.opening_letters,
		data.seed.to_int(), terrain, data.rack_seed.to_int(), data.combat_seed.to_int(), data.seed_word, rules)
