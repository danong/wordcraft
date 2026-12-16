extends SceneTree

const Generator := preload("res://src/level_generator.gd")
const Routes := preload("res://src/generated_routes.gd")
const Terrain := preload("res://src/generated_terrain.gd")
const Fixture := preload("res://tests/game_fixture.gd")
const Diagnostics := preload("res://tests/generation_diagnostics.gd")
const Level := preload("res://src/level_definition.gd")
const Session := preload("res://src/session.gd")

var _failures := 0

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var maps: Array[Diagnostics.MapStats] = []
	var topologies := {}
	var entrance_counts := {}
	var exit_counts := {}
	var enhancement_types := {}
	var adjacent_edges := 0
	var between_sites := 0
	var portraits := 0
	var retried := 0
	var fallback := 0
	_check(Generator.spelling_seed("HELLO") == 844380939, "FNV-1a spelling reference")
	for invalid: String in ["", "A", "AA", "ABCDEFGHIJK", "F!RE", "ÉTÉ", "A B C"]:
		_check(Generator.generate(invalid) == null, "reject seed %s" % invalid)
	_check(Generator.generate("  fIrE ").level.seed_word == "FIRE", "normalize CLI-style input")
	_check(Generator.generate("ZZZZZZZZZZ").score == 100, "generator does not consult the corpus")
	_check(Generator.generate("QUIZZICAL").score == 38, "total Scrabble score")
	for word: String in _sample():
		var result := Generator.generate(word)
		if not _check(result != null, "%s generates" % word):
			continue
		var replay := Generator.generate(word)
		var level := result.level
		var map := Diagnostics.measure(level, result.score, result.attempts, result.used_fallback)
		maps.append(map)
		adjacent_edges += map.adjacent
		between_sites += map.between
		topologies[map.topology] = int(topologies.get(map.topology, 0)) + 1
		portraits += int(level.size.y > level.size.x)
		retried += int(result.attempts > 1)
		fallback += int(result.used_fallback)
		var tier := (word.length() - 3) >> 1
		var expected := [Vector2i(10, 8), Vector2i(12, 10), Vector2i(14, 12), Vector2i(16, 12)][tier] as \
			Vector2i
		_check(level.size == expected or level.size == Vector2i(expected.y, expected.x), "%s size" % word)
		_check(level.wave_count == word.length() and level.initial_core == 10, "%s wave count and core" \
			% word)
		_check(level.opening_letters == word and result.score == Session.score(word), \
			"%s spelling and score" % word)
		_check(_snapshot(level) == _snapshot(replay.level), "%s full deterministic definition" % word)
		_check(level.rack_seed != level.combat_seed and level.seed != level.rack_seed
			and level.seed != level.combat_seed, "%s distinct session streams" % word)
		_check_routes(map, entrance_counts, exit_counts)
		_check_tiles(map, enhancement_types)
		var count := 0
		var hp := 0.0
		for index: int in level.wave_count:
			var wave := level.wave_at(index)
			_check(wave.is_valid() and wave.count > count and wave.hp_scale > hp, "%s wave progression" % \
				word)
			_check(wave.interval >= 0.49 and wave.interval <= 0.92 and wave.speed_scale <= 1.15
				and wave.armor_bonus("tank") == 0.0, "%s conservative wave bounds" % word)
			count = wave.count
			hp = wave.hp_scale
		_check(level.wave_at(0).count <= 9, "%s manageable opening count" % word)
	_check(adjacent_edges < 512 and between_sites >= 2000, \
		"seed sample improves road spacing and retains useful intervening sites")
	_check(maps.size() == 512, "sample covers 64 words per supported length")
	for name: String in ["independent", "branching", "converging"]:
		_check(topologies.get(name, 0) >= 50, "frequent %s maps" % name)
	_check(entrance_counts.size() == 3 and exit_counts.size() == 3, \
		"observed all entrance and exit counts")
	_check(enhancement_types.size() == 3 and portraits > 60, \
		"all three elemental-era enhancements and portrait maps occur")
	_check(fallback < 5 and retried < 180, "bounded retries and rare fallback")
	for size: Vector2i in [Vector2i(10, 8), Vector2i(12, 10), Vector2i(14, 12), Vector2i(16, 12)]:
		var routes := Routes.fallback(size)
		Routes.transform(routes, size, true, true, true)
		var network := Routes.validate(Vector2i(size.y, size.x), routes)
		_check(network != null, "valid transformed fallback for %s" % size)
		_check(Routes.validate(Vector2i(size.y, size.x), [routes[0], routes[0].duplicate()]) == null,
			"duplicate route rejected")
	for score: int in range(4, 101):
		_check(Terrain.blocked_count(100, score) >= Terrain.blocked_count(100, score - 1),
			"blocked target is monotonic at score %d" % score)
	_check(Terrain.blocked_count(100, 3) == 5 and Terrain.blocked_count(100, 35) == 15, \
		"coverage endpoints")
	_check_invalid_maps()
	_check_wave_difficulty()
	_check_round_robin()
	_check_runtime("FIRE")
	_check_runtime("TRAMPOLINE")
	_check_runtime("ASSESSMENT")
	print(Diagnostics.report(maps))
	if "--report" in OS.get_cmdline_user_args():
		_check(Diagnostics.save_contact_sheet(maps, "res://build/generated-maps.png") == OK, \
			"save contact sheet")
		var report := FileAccess.open("res://build/generation-report.txt", FileAccess.WRITE)
		report.store_line(Diagnostics.report(maps))
	quit(int(_failures > 0))

func _sample() -> PackedStringArray:
	var bands := {}
	for length: int in range(3, 11):
		bands[length] = []
	for word: String in FileAccess.get_file_as_string("res://data/dictionary.txt").split("\n", false):
		if bands.has(word.length()):
			bands[word.length()].append([Session.score(word), word])
	var sample := PackedStringArray()
	for length: int in range(3, 11):
		var band: Array = bands[length]
		band.sort_custom(func(a: Array, b: Array) -> bool:
			return a[0] < b[0] if a[0] != b[0] else a[1] < b[1])
		for index: int in 64:
			var position := roundi(index * (band.size() - 1) / 63.0)
			sample.append(band[position][1])
	return sample

func _snapshot(level: Level) -> Array:
	var data := [level.size, level.seed_word, level.seed, level.rack_seed, level.combat_seed,
		level.opening_letters, level.initial_core]
	for index: int in level.route_count:
		data.append(level.route_at(index))
	for index: int in level.wave_count:
		var wave := level.wave_at(index)
		data.append([wave.count, wave.interval, wave.hp_scale, wave.speed_scale,
			wave._kinds, wave._cutoffs, wave._armor_bonus])
	for y: int in level.size.y:
		for x: int in level.size.x:
			data.append(level.terrain_at(Vector2i(x, y)))
	return data

func _check_routes(map: Diagnostics.MapStats, entrance_counts: Dictionary, exit_counts: \
	Dictionary) -> void:
	var routes: Array[Array] = []
	var entries := {}
	var exits := {}
	var road := {}
	for index: int in map.level.route_count:
		var cells: Array[Vector2i] = []
		for cell: Vector2 in map.level.route_at(index):
			cells.append(Vector2i(cell))
			road[Vector2i(cell)] = true
		entries[cells[0]] = true
		exits[cells[-1]] = true
		routes.append(cells)
		_check(cells.size() - 1 >= maxi(map.level.size.x, map.level.size.y) + 2, \
			"%s minimum route length" % map.word)
	entrance_counts[entries.size()] = true
	exit_counts[exits.size()] = true
	var network := Routes.validate(map.level.size, routes)
	_check(network != null, "%s directed network invariants" % map.word)
	_check(map.longest <= 2 and map.between == Routes.spacing(routes, network.road).between.size(),
		"%s limits adjacent stretches and protects the space between roads" % map.word)
	_check(road.size() == map.road and map.road_share() <= 0.50, "%s road coverage" % map.word)
	for cell: Vector2i in road:
		_check(map.level.terrain_at(cell) == Level.Terrain.ROAD, "%s road/terrain disjointness" % \
			map.word)

func _check_tiles(map: Diagnostics.MapStats, enhancement_types: Dictionary) -> void:
	var level := map.level
	var nearby: Dictionary[Vector2i, bool] = {}
	for index: int in level.route_count:
		var adjacent: Dictionary[Vector2i, bool] = {}
		for point: Vector2 in level.route_at(index):
			for dx: int in range(-2, 3):
				for dy: int in range(-2 + absi(dx), 3 - absi(dx)):
					var cell := Vector2i(point) + Vector2i(dx, dy)
					nearby[cell] = true
					if absi(dx) + absi(dy) == 1 and level.is_buildable(cell):
						adjacent[cell] = true
		_check(adjacent.size() >= 6, "%s route has nearby build sites" % map.word)
	var horizontal := false
	var vertical := false
	for y: int in level.size.y:
		for x: int in level.size.x:
			var cell := Vector2i(x, y)
			var tile := level.terrain_at(cell)
			if tile in Level.ENHANCEMENTS:
				enhancement_types[tile] = true
				_check(level.is_buildable(cell) and nearby.has(cell), "%s enhanced tile in reach" % map.word)
			elif tile == Level.Terrain.BLOCKED:
				_check(not level.is_buildable(cell), "%s blocked tile" % map.word)
			horizontal = horizontal or _buildable_strip(level, cell, Vector2i.RIGHT)
			vertical = vertical or _buildable_strip(level, cell, Vector2i.DOWN)
	var non_road := level.size.x * level.size.y - map.road
	var target := 0.05 + 0.10 * clampf((map.score - 3) / 32.0, 0.0, 1.0)
	_check(horizontal and vertical, "%s buildable corridors" % map.word)
	_check(absf(map.blocked - non_road * target) <= 0.5, "%s blocked quota" % map.word)
	_check(absf(map.enhanced - non_road * 0.05) <= 0.5, "%s enhanced quota" % map.word)

func _buildable_strip(level: Level, start: Vector2i, direction: Vector2i) -> bool:
	for index: int in 4:
		if not level.is_buildable(start + index * direction):
			return false
	return true

func _check_invalid_maps() -> void:
	var size := Vector2i(10, 8)
	var routes := Routes.fallback(size)
	var reversed: Array = routes[0].duplicate()
	reversed.reverse()
	_check(Routes.validate(size, [routes[0], reversed]) == null, "opposing routes rejected")
	var broken: Array = routes[0].duplicate()
	broken[2] = Vector2i(3, 2)
	_check(Routes.validate(size, [broken]) == null, "discontinuous routes rejected")
	var loop: Array = routes[0].duplicate()
	loop.insert(3, loop[1])
	_check(Routes.validate(size, [loop]) == null, "repeated cells rejected")
	_check(Routes.validate(size, [[Vector2i(0, 2), Vector2i(1, 2)]]) == null, "short routes rejected")
	var folded: Array[Vector2i] = []
	for x: int in range(7):
		folded.append(Vector2i(x, 2))
	for x: int in range(6, 1, -1):
		folded.append(Vector2i(x, 3))
	folded.append(Vector2i(2, 4))
	for x: int in range(3, 10):
		folded.append(Vector2i(x, 4))
	_check(Routes.validate(size, [folded]) == null, \
		"long adjacent folds within one route are rejected")
	var wave := Level.Wave.new(4, 1.0, PackedStringArray(["standard"]), PackedFloat64Array([1.0]))
	var waves: Array[Level.Wave] = [wave]
	var tiles: Dictionary[Vector2i, Level.Terrain] = {Vector2i(0, 2): Level.Terrain.BLOCKED}
	_check(Level.create(size, routes, waves, 20, "", 42, tiles) == null, \
		"level disallows overlapping road and terrain")
	tiles.clear()
	tiles[Vector2i(1, 1)] = Level.Terrain.DMG
	var level := Level.create(size, routes, waves, 20, "", 42, tiles)
	tiles[Vector2i(1, 1)] = Level.Terrain.BLOCKED
	_check(level.terrain_at(Vector2i(1, 1)) == Level.Terrain.DMG, \
		"level owns independent terrain data")

func _check_round_robin() -> void:
	var level := Generator.generate("GIZMO").level
	_check(level.route_count == 2 and level.route_at(0)[0] == level.route_at(1)[0],
		"GIZMO exercises a complete branching route pair")
	var session := Fixture.generated_session(level)
	_check(session.start_wave(), "branching run starts")
	Fixture.advance(session, 168)
	_check(session.combat.enemies.size() == 3, "three opening enemies have spawned")
	for index: int in session.combat.enemies.size():
		_check(session.combat.enemies[index].route == level.route_at(index % level.route_count),
			"branches assigned round robin as complete routes")

func _check_wave_difficulty() -> void:
	var easy := Generator.generate("AAA").level
	var hard := Generator.generate("ZZZ").level
	for index: int in easy.wave_count:
		_check(easy.wave_at(index).hp_scale < hard.wave_at(index).hp_scale
			and easy.wave_at(index).count <= hard.wave_at(index).count, \
				"score increases waves at equal length")

func _check_runtime(word: String) -> void:
	var level := Generator.generate(word).level
	var session := Fixture.generated_session(level)
	var opening := session.rack
	_check(opening.length() == 10 and Session.remainder(opening, word) != "!", \
		"%s complete opening rack" % word)
	var blocked := Vector2i(-1, -1)
	var enhanced := Vector2i(-1, -1)
	for y: int in level.size.y:
		for x: int in level.size.x:
			var cell := Vector2i(x, y)
			var tile := level.terrain_at(cell)
			if tile == Level.Terrain.BLOCKED:
				blocked = cell
			elif tile in Level.ENHANCEMENTS:
				enhanced = cell
	_check(blocked.x >= 0 and not session.place(word, blocked).is_empty()
		and session.rack == opening, "%s blocked placement preserves rack" % word)
	_check(session.place(word, enhanced).is_empty(), "%s enhanced terrain permits placement" % word)
	_check(session.start_wave(), "%s wave starts" % word)
	Fixture.advance(session, 56)
	_check(session.combat.enemies.size() == 1 and session.combat.enemies[0].route == level.route_at(0),
		"%s combat spawns on generated route" % word)
	_check(Fixture.advance(session, 4800) and not session.combat.active, "%s wave completes" % word)
	var restarted := session.restart()
	_check(restarted.level == level and restarted.rack == opening and restarted.combat.wave == 0
		and restarted.combat.core == 10 and restarted.towers.is_empty(), "%s deterministic restart" % \
			word)

func _check(condition: bool, description: String) -> bool:
	if not condition:
		_failures += 1
		printerr(description)
	return condition
