extends SceneTree

const Session := preload("res://src/session.gd")
const Fixture := preload("res://tests/game_fixture.gd")
const Combat := preload("res://src/combat.gd")
var failures := 0

func check(condition: bool, description: String) -> void:
	if not condition:
		failures += 1
		printerr("FAIL session: " + description)

func _initialize() -> void:
	_test_level_validation()
	_test_alternate_level()
	var session := Fixture.opening_session()
	check(Session.score("  Sniper ") == 8 and Session.score("quiz") == 22, "Scrabble values")
	check(Session.normalize("aB") == "" and Session.normalize("FİRE") == "", "ASCII and minimum length")
	check(Session.remainder("FIRE", "FIRR") == "!", "Letter multiplicity")
	check(session.rack.length() == 10 and session.word_error("fire") == "", "Initial playable rack")
	check("FIRE" in session.rack_words() and "STONE" in session.rack_words(), "Rack index finds constructible words")
	session.rack = "FIR"
	check(session.rack_words().is_empty(), "Rack index excludes unconstructible words")
	session.rack = "FIRESTONEI"
	var original: String = session.rack
	check(session.place("FIRE", Vector2i(0, 2)) != "" and session.rack == original and session.towers.is_empty(), "Failed placement is atomic")
	check(session.place("fire", Vector2i(0, 0)) == "" and session.rack.length() == 6, "Valid placement spends letters")
	original = session.rack
	check(session.place("STONE", Vector2i(0, 0)) != "" and session.rack == original, "Occupied cell is rejected")
	var spelling := Fixture.catalog_session(Fixture.MECHANICS_CATALOG, Fixture.MECHANICS_DICTIONARY)
	Fixture.configure(spelling, "RAFTAIMTEA")
	check(spelling.place("RAFT", Vector2i(0, 0)) == "", "First board-word member")
	check(spelling.place("AIM", Vector2i(1, 0)) == "", "Second board-word member")
	var previews := spelling.preview_words("TEA", Vector2i(2, 0))
	check(previews.size() == 1 and previews[0]["text"] == "RAT", "Hover previews RAT")
	check(spelling.board_words.is_empty() and spelling.rack == "TEA"
		and not spelling.corpus._standard_definitions.has("RAT") and not spelling.corpus._standard_definitions.has("TEA"),
		"Preview leaves run state and the shared definition cache untouched")
	check(spelling.place("TEA", Vector2i(2, 0)) == "", "Third board-word member")
	check(spelling.board_words.size() == 1, "Placement recognizes the previewed word")
	check(spelling.towers[0].bonuses[Vector2i.RIGHT].word == "RAT", "Enchantments reach combat data")
	check(spelling.start_wave() and not spelling.start_wave(), "Cannot start a wave twice")
	spelling.rack = "FIRE"
	check(spelling.place("FIRE", Vector2i(3, 0)) != "" and spelling.rack == "FIRE", "Combat blocks construction")
	check(not spelling.exchange(), "Combat blocks exchange")
	check_rack_purchases()
	_check_random_racks()
	quit(failures)

func _check_random_racks() -> void:
	var words := PackedStringArray(["ART", "RAT", "STONE"])
	check(not Session.covers_five("ARTZZZZZZZ", words), "Anagrams cannot reuse tiles")
	check(Session.covers_five("AARRTT", words), "Repeated words can use separate copies")
	check(Session.covers_five("NOTES", words), "One five-letter word qualifies")
	var run := Session.new(Session.DefaultLevel.create(), Fixture.local_corpus(["ZZZ"]))
	var replay := run.restart()
	check(run.rack.begins_with("FIRESTONE") and run.rack == replay.rack,
		"Fixed openings skip the common word requirement")
	for game: Session in [run, replay]:
		Fixture.configure(game, "FIRE", 10)
		check(game.exchange() and game.rack.count("Z") >= 6, "Bounded fallback covers five tiles")
	check(run.rack == replay.rack and run.rng.state == replay.rng.state, "Seeded reroll replay")

func check_rack_purchases() -> void:
	var session := Fixture.opening_session()
	var original := session.rack
	var random_state := session.rng.state
	check(not session.expand_rack() and session.rack == original
		and session.rack_capacity == Session.BASE_RACK_CAPACITY and session.rng.state == random_state,
		"Unaffordable expansion keeps letters, capacity and random state")

	session.coins = session.reroll_cost() - 1
	check(not session.exchange() and session.rng.state == random_state, "Unaffordable reroll is atomic")
	session.coins += 1
	check(session.exchange() and session.coins == 0
		and Session.covers_five(session.rack, session.corpus.common_words()), "Paid reroll draws a qualifying rack")
	Fixture.configure(session, session.rack, session.reroll_cost())
	random_state = session.rng.state
	check(not session.exchange() and session.rng.state == random_state, "Only one reroll is allowed per build")

	session.rack = "FIRE"
	session.coins = session.expansion_cost() * (Session.MAX_RACK_CAPACITY - session.rack_capacity + 1)
	var expected_balance := session.coins - session.expansion_cost()
	check(session.expand_rack() and session.rack.begins_with("FIRE") and session.rack.length() == 5
		and session.rack_capacity == Session.BASE_RACK_CAPACITY + 1 and session.coins == expected_balance,
		"Expansion charges once and immediately appends one tile, preserving the old slots and letters")
	session.rack = "TRAMPOLINES"
	check("TRAMPOLINES" in session.rack_words(), "An expanded rack discovers words longer than ten letters")
	session.rack = "TRAMPOLINEE"
	check("TRAMPOLINES" not in session.rack_words() and "TRAMPOLINE" in session.rack_words(),
		"Expanded word discovery still respects letter multiplicity")
	session.rack = "FIRE"
	while not session.rack_at_capacity_limit():
		if not session.expand_rack():
			check(false, "An affordable expansion below the limit succeeds")
			return
	original = session.rack
	random_state = session.rng.state
	expected_balance = session.coins
	check(not session.expand_rack() and session.coins == expected_balance and session.rack == original
		and session.rng.state == random_state, "An expansion at the limit does not transact")
	session.start_wave()
	check(not session.exchange() and not session.expand_rack() and session.coins == expected_balance + original.length()
		and session.rack.is_empty(), "Combat blocks purchases before changing state")

func _test_level_validation() -> void:
	var size := Vector2i(2, 2)
	var routes: Array[Array] = [[Vector2i.ZERO, Vector2i(1, 0)]]
	var wave := LevelDefinition.Wave.new(1, 0.4, PackedStringArray(["standard"]), PackedFloat64Array([1.0]))
	var waves: Array[LevelDefinition.Wave] = [wave]
	check(LevelDefinition.create(size, routes, waves, 1, "QQ", 0) != null,
		"Level validation accepts opening letters independently of the dictionary")
	for dimensions: Vector2i in [Vector2i(0, 2), Vector2i(2, -1)]:
		check(LevelDefinition.create(dimensions, routes, waves, 1, "", 0) == null, "Reject invalid dimensions")
	check(LevelDefinition.create(size, routes, waves, 0, "", 0) == null, "Reject zero core HP")
	check(LevelDefinition.create(size, [], waves, 1, "", 0) == null, "Require routes")
	check(LevelDefinition.create(size, routes, [], 1, "", 0) == null, "Require waves")
	for endpoint: Vector2i in [Vector2i.ZERO, Vector2i(1, 1), Vector2i(2, 0)]:
		check(LevelDefinition.create(size, [[Vector2i.ZERO, endpoint]], waves, 1, "", 0) == null,
			"Reject repeated, diagonal, and out-of-bounds route points")
	for letters: String in ["AA?", "lower", "AAAAAAAAAAA"]:
		check(LevelDefinition.create(size, routes, waves, 1, letters, 0) == null, "Reject invalid rack letters")
	var kinds := PackedStringArray(["runner", "tank"])
	var cutoffs := PackedFloat64Array([0.5, 1.0])
	var invalid_waves: Array[LevelDefinition.Wave] = [
		LevelDefinition.Wave.new(0, 0.4, kinds, cutoffs),
		LevelDefinition.Wave.new(1, 0.0, kinds, cutoffs),
		LevelDefinition.Wave.new(1, INF, kinds, cutoffs),
		LevelDefinition.Wave.new(1, 0.4, kinds, cutoffs, -1.0),
		LevelDefinition.Wave.new(1, 0.4, kinds, cutoffs, 1.0, NAN),
		LevelDefinition.Wave.new(1, 0.4, kinds, cutoffs, 1.0, 1.0, {"tank": -1.0}),
		LevelDefinition.Wave.new(1, 0.4, kinds, PackedFloat64Array([1.0, 1.0])),
		LevelDefinition.Wave.new(1, 0.4, kinds, PackedFloat64Array([0.5, 0.9])),
		LevelDefinition.Wave.new(1, 0.4, kinds, PackedFloat64Array([1.0])),
		LevelDefinition.Wave.new(1, 0.4, PackedStringArray(["unknown", "tank"]), cutoffs),
	]
	for invalid: LevelDefinition.Wave in invalid_waves:
		check(LevelDefinition.create(size, routes, [invalid], 1, "", 0) == null, "Reject invalid wave")
	var level := LevelDefinition.create(size, routes, waves, 1, "", 0)
	var route := level.route_at(0)
	route[0] = Vector2.ONE
	waves.clear()
	check(level.route_at(0)[0] == Vector2.ZERO and level.wave_count == 1,
		"Mutating input or returned collections cannot change a level")

func _test_alternate_level() -> void:
	var session := Fixture.alternate_session()
	var level := session.level
	var opening := session.rack
	check(opening.begins_with("TEARAT") and not session.dictionary.has("TEARAT"),
		"Opening letters are independent of dictionary words")
	for cell: Vector2i in [Vector2i(-1, 0), Vector2i(8, 0), Vector2i(0, -1), Vector2i(0, 13),
			Vector2i(0, 1), Vector2i(1, 1), Vector2i(3, 4), Vector2i(7, 8)]:
		check(not session.place("TEA", cell).is_empty() and session.rack == opening,
			"Placement rejects off-board cells and the whole route without spending tiles")
	var first_trace := _alternate_campaign(session)
	session.rack = "TEA"
	session.coins = 15
	var restarted := session.restart()
	check(restarted.level == level and is_same(restarted.dictionary, session.dictionary)
		and restarted.combat.core == 9 and restarted.combat.wave == 0
		and restarted.combat.outcome.is_empty() and restarted.combat.enemies.is_empty()
		and restarted.rack == opening and restarted.coins == 0 and restarted.towers.is_empty(),
		"Restart reuses the level and corpus and resets mutable state")
	check(first_trace == _alternate_campaign(restarted), "Restart reproduces draws, spawns and leaks")
	var placement_run := restarted.restart()
	check(placement_run.place("TEA", Vector2i(1, 2)).is_empty(), "Placement accepts open alternate cells")

func _alternate_campaign(session: GameSession) -> Array:
	var trace: Array = [session.rack]
	var mix_rng := RandomNumberGenerator.new()
	mix_rng.seed = session.level.seed
	for wave_index: int in session.level.wave_count:
		session.coins = session.reroll_cost()
		check(session.exchange() and session.start_wave(), "Alternate wave starts through session commands")
		trace.append(session.rack)
		var seen: Dictionary[int, bool] = {}
		var leak_ticks: Array[int] = []
		var configured := session.level.wave_at(wave_index)
		for tick: int in 2500:
			var last_core := session.combat.core
			var cleared := session.step()
			for enemy: Combat.Enemy in session.combat.enemies:
				var id := enemy.get_instance_id()
				if seen.has(id):
					continue
				var route := session.level.route_at(seen.size() % session.level.route_count)
				check(enemy.route == route and enemy.progress > 0.0
					and enemy.position.distance_to(route[0]) > 0.0, "Spawn traverses the next authored route")
				var kind := "runner" if wave_index == 0 else ("tank" if mix_rng.randf() < 0.5 else "standard")
				check(enemy.kind == kind, "Spawn uses the authored mix and preserves RNG draws")
				if wave_index == 0:
					check(is_equal_approx(enemy.max_hp, 4.8) and is_equal_approx(enemy.speed, 2.4),
						"Runner uses authored wave scaling")
				elif kind == "tank":
					check(is_equal_approx(enemy.armor, 3.0), "Tank uses authored armor bonus")
				seen[id] = true
				trace.append([tick, enemy.kind, enemy.max_hp, enemy.speed, enemy.armor])
			if session.combat.core != last_core:
				leak_ticks.append(tick)
				trace.append([tick, session.combat.core])
			if cleared:
				break
		check(seen.size() == configured.count, "Wave spawns the configured enemy count")
		check(session.combat.core == (6 if wave_index == 0 else 2), "All exits charge the same core")
		check(session.combat.report.leaks == [1, 1, 1] if wave_index == 0 else session.combat.report.leaks == [2, 1, 1], "Report leaks per lane")
		if wave_index == 0:
			check(leak_ticks.size() == 3 and session.can_build(), "Distinct route leaks precede the next build")
	check(session.combat.outcome == "won" and not session.start_wave(),
		"Clearing the configured final wave ends the run")
	return trace

