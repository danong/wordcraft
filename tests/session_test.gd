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
	_test_balance()
	_test_opportunity()
	_test_development()
	_test_wordplay()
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
	for seed_value: int in range(64):
		session.rng.seed = seed_value
		session.rack = "ZZZZZZZZZ"
		session.refill()
		var playable := false
		for word: String in session.catalog:
			playable = playable or session.word_error(word).is_empty()
		check(playable and session.rack.length() == 10, "Refill guarantees playable ten-letter rack")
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
	check_upgrades(spelling)
	check(spelling.start_wave() and not spelling.start_wave(), "Cannot start a wave twice")
	spelling.rack = "FIRE"
	check(spelling.place("FIRE", Vector2i(3, 0)) != "" and spelling.rack == "FIRE", "Combat blocks construction")
	check(not spelling.exchange(), "Combat blocks exchange")
	check_rack_purchases()
	_check_refill_order()
	_check_random_racks()
	check_wave_income()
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

func _check_refill_order() -> void:
	var session := Fixture.opening_session()
	var trial := RandomNumberGenerator.new()
	trial.seed = 0
	while "AEIOU"[trial.randi_range(0, 4)] != "E":
		trial.seed += 1
	session.rng.seed = trial.seed
	Fixture.configure(session, "FIRZZZZZZ")
	session.refill()
	check(session.rack == "FIRZZZZZZE" and session.rng.state == trial.state,
		"A natural draw that completes FIRE prevents rescue and preserves all rack tiles")

	var spread := false
	for seed_value: int in 12:
		session.rng.seed = seed_value
		Fixture.configure(session, "ZZZZZZZZZ")
		session.refill()
		var words := session.rack_words()
		var contiguous := false
		for word: String in words:
			contiguous = contiguous or session.rack.contains(word)
		spread = spread or (not words.is_empty() and not contiguous)
		check(session.rack.count("Z") >= 7, "Rescue replaces only the tiles needed for a word")
	check(spread, "Rescue can spread a playable word across different rack positions")

	var specialist := Fixture.catalog_session("res://tests/fixtures/catalog_v2.json",
		"res://tests/fixtures/dictionary_v2.txt")
	Fixture.configure(specialist, "ZZZ")
	specialist.refill(true)
	var offers := false
	for word: String in specialist.rack_words():
		offers = offers or word in specialist.corpus._specialists
	check(specialist.rack.begins_with("ZZZ") and offers,
		"Specialist insertion offers a playable specialist while preserving retained letters")

func check_rack_purchases() -> void:
	var session := Fixture.opening_session()
	var original := session.rack
	var random_state := session.rng.state
	check(not session.expand_rack() and session.rack == original
		and session.rack_capacity == Session.BASE_RACK_CAPACITY and session.rng.state == random_state,
		"Unaffordable expansion keeps letters, capacity and random state")
	session.coins = 1
	check(session.reroll_cost() == 2 and not session.exchange(), "Opening reroll requires two coins")
	session.coins = 2
	check(session.exchange() and session.coins == 0 and session.reroll_cost() == 5,
		"First reroll spends two coins and subsequent rolls cost five")
	original = session.rack
	random_state = session.rng.state
	check(not session.exchange() and session.rack == original and session.rng.state == random_state,
		"An unaffordable reroll leaves the rack and random state intact")
	session.coins = session.reroll_cost()
	check(session.exchange() and session.coins == 0 and session.rack.length() == session.rack_capacity
		and not session.rack_words().is_empty(), "A paid reroll uses the existing guaranteed draw")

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
	check(not session.exchange() and not session.expand_rack() and session.coins == expected_balance
		and session.rack == original, "Combat blocks purchases before changing state")

func check_wave_income() -> void:
	var session := Fixture.create_session()
	var cell := Vector2i.ZERO
	if not Fixture.place(session, "BANK", cell).is_empty():
		check(false, "BANK places with only letters")
		return
	var income := floori(session.tower_at(cell).configuration.behaviors[0].parameters.coin_amount)
	session.coins = 2
	check(session.exchange() and session.start_wave(), "Bank test uses the first reroll")
	check(Fixture.advance(session, 7200), "Bank test wave finishes within the tick budget")
	check(not session.combat.active and session.combat.outcome.is_empty() and income > 0
		and session.coins == mini(income, 2) + 2 and session.reroll_cost() == 2,
		"A cleared wave deposits both rewards and resets the price")
	check(session.exchange() and session.coins == mini(income, 2), "First reroll spends two earned coins")
	check(not session.step() and session.coins == mini(income, 2), "Stepping between waves does not repay income")

func check_upgrades(session: GameSession) -> void:
	var cell := Vector2i.ZERO
	var tower := session.tower_at(cell)
	var initial_configuration := tower.configuration
	var original_board_words := session.board_words.duplicate(true)
	session.rack = "RAPIDX"
	var preview := session.preview_upgrade("Rapid", cell)
	check(preview != null and tower.configuration == initial_configuration
		and tower.upgrades.count(null) == 3 and session.rack == "RAPIDX", "Upgrade preview is read-only")
	check(session.upgrade("Rapid", cell) == "" and session.rack == "X"
		and tower.upgrades[0].word == "RAPID", "Upgrade spends the exact tiles into the first free slot")
	check(is_equal_approx(preview.behaviors[0].parameters.interval,
		tower.configuration.behaviors[0].parameters.interval), "Upgrade preview matches committed configuration")
	check(tower.configuration.behaviors[0].parameters.interval < initial_configuration.behaviors[0].parameters.interval,
		"RAPID changes the live tower's attack interval")
	session.rack = "RAPID"
	var installed_configuration := tower.configuration
	check(session.upgrade("rapid", cell, 1) != "" and session.upgrade("RAPID", cell, 0) != ""
		and session.rack == "RAPID" and tower.configuration == installed_configuration
		and tower.upgrades[1] == null, "Duplicate upgrades are rejected atomically, including same-slot replacements")
	session.rack = "RAX"
	check(session.upgrade("RAT", cell) != "" and session.upgrade("RAX", cell) != ""
		and session.rack == "RAX" and tower.configuration == installed_configuration, "Invalid word and missing tiles are atomic")
	session.rack = "RAT"
	check(session.upgrade("RAT", cell, -2) != "" and session.upgrade("RAT", cell, 3) != ""
		and session.upgrade("RAT", Vector2i(12, 0)) != "" and session.rack == "RAT"
		and tower.configuration == installed_configuration, "Invalid slots and missing towers are atomic")
	check(session.upgrade("RAT", cell, 2) == "" and tower.upgrades[1] == null
		and tower.upgrades[2].word == "RAT", "Explicit selection can fill any empty slot")
	session.rack = "ICE"
	check(session.upgrade("ICE", cell) == "" and tower.upgrades[1].word == "ICE", "Default selection fills the remaining gap")
	session.rack = "FIRE"
	installed_configuration = tower.configuration
	check(session.upgrade("FIRE", cell) != "" and session.preview_upgrade("FIRE", cell) == null
		and tower.configuration == installed_configuration and session.rack == "FIRE", "Full towers require explicit replacement")
	check(session.preview_upgrade("FIRE", cell, 0) != null and session.upgrade("FIRE", cell, 0) == ""
		and session.rack.is_empty() and tower.upgrades[0].word == "FIRE", "Replacement spends new letters without refund")
	check(tower.definition.entry.word == "RAFT" and session.board_words == original_board_words
		and tower.bonuses[Vector2i.RIGHT].word == "RAT", "Upgrades preserve the base word and board enchantment")
	var replaced_damage := tower.configuration.behaviors[0].parameters.damage
	session.rack = "ART"
	check(session.place("ART", Vector2i(4, 1)) == "" and tower.upgrades[0].word == "FIRE"
		and tower.configuration.behaviors[0].parameters.damage == replaced_damage, "Board reconciliation preserves upgrades without compounding power")
	session.rack = "ART"
	session.combat.active = true
	check(session.upgrade("ART", cell, 0) != "" and session.preview_upgrade("ART", cell, 0) == null
		and session.rack == "ART" and tower.upgrades[0].word == "FIRE", "Combat blocks upgrades and replacements")
	session.combat.active = false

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
		and restarted.rack == opening and restarted.coins == 2 and restarted.towers.is_empty(),
		"Restart reuses the level and corpus and resets mutable state")
	check(first_trace == _alternate_campaign(restarted), "Restart reproduces draws, spawns and leaks")
	var placement_run := restarted.restart()
	check(placement_run.place("TEA", Vector2i(1, 2)).is_empty(), "Placement accepts open alternate cells")

func _alternate_campaign(session: GameSession) -> Array:
	var trace: Array = [session.rack]
	var mix_rng := RandomNumberGenerator.new()
	mix_rng.seed = session.level.seed
	for wave_index: int in session.level.wave_count:
		session.coins = 2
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
		check(session.combat.coins_earned == 2 * (wave_index + 1), "Every clear including victory pays once")
		if wave_index == 0:
			check(leak_ticks.size() == 3 and session.can_build(), "Distinct route leaks precede the next build")
	check(session.combat.outcome == "won" and not session.start_wave(),
		"Clearing the configured final wave ends the run")
	return trace

func _test_balance() -> void:
	var Generator := preload("res://src/level_generator.gd")
	var old := Generator.generate("CAT", CampaignBalance.parse("original-v3")).level
	var current := Generator.generate("CAT", CampaignBalance.parse("development-v7")).level
	check(old.initial_core == 20 and current.initial_core == 10, "Versioned starting health")
	for index in 3:
		var wave := current.wave_at(index)
		var base := old.wave_at(index)
		check(wave.count == roundi(1.5 * base.count) and is_equal_approx(wave.hp_scale,
			base.hp_scale * [3.0, 3.375, 4.5][index]), "Scaled counts and quadratic health")
	for spec in ["unknown", "original-v3:count=0", "escalation-v4:core=0.5", "original-v3:bad=1"]:
		check(CampaignBalance.parse(spec) == null, "Reject invalid spec " + spec)
	var rules := CampaignBalance.parse("original-v3:core=50:reward=3:first=1")
	var run := Session.new(Session.DefaultLevel.create(rules), Fixture.local_corpus())
	var restored := Session.from_build_snapshot(run.build_snapshot(), run.corpus)
	check(restored.level.balance.spec == rules.spec and restored.restart().reroll_cost() == 1,
		"Snapshot and restart retain overrides")
	check(restored.start_wave() and Fixture.advance(restored, 7200) and restored.coins == 3,
		"Override pays without income towers")
	var defeat := Fixture.opening_session()
	for wave in 2:
		check(defeat.start_wave() and Fixture.advance(defeat, 7200), "Undefended wave ends")
	check(defeat.combat.outcome == "lost" and defeat.coins == 4, "Defeat grants no reward")

func _test_wordplay() -> void:
	var level := Session.DefaultLevel.create(CampaignBalance.parse("wordplay-v5"))
	var run := Session.new(level, Fixture.local_corpus(), true, CampaignConfig.authored(level, "Patron"))
	run.coins = 54
	check(not run.buy_wildcard() and not run.swap_letter(-1, "A") and not run.swap_letter(0, "?")
		and run.coins == 54, "Full rack and invalid swaps charge nothing")
	run.rack = "TX"
	check(run.swap_letter(1, "E") and not run.swap_letter(1, "E") and run.buy_wildcard()
		and run.coins == 50 and "TEA" in run.hints() and run.word_error("TEA").is_empty(),
		"Swap and wildcard enable a playable hint")
	var copy := Session.from_build_snapshot(run.build_snapshot(), run.corpus)
	check(copy.rack == "TE?" and copy.buff == "Patron" and copy.place("TEA", Vector2i.ZERO) == ""
		and copy.rack.is_empty() and Session.remainder("?TT", "TT") == "?", "Wildcards persist and spend last")
	copy.rack = "R??"
	check(copy.upgrade("RAT", Vector2i.ZERO) == "" and copy.rack.is_empty(), "Multiple wildcards fund upgrades")
	var support := run.corpus.upgrade_for("COACH")
	var original := support.composition_key()
	for i in 4:
		Fixture.place(run, ["COACH", "OAR", "AIM", "COACH"][i], Vector2i(i, 0))
	var cell := Vector2i(4, 0)
	run.rack = "HARVEST"
	var preview := run.preview_placement(run.rack, cell)
	check(preview.words.size() == 1 and preview.words[0].text == "COACH"
		and run.board_words.is_empty() and run.place(run.rack, cell) == "", "Preview a semantic support word")
	var source := run.towers[1]
	var strength: float = run.board_words[0].strength
	var aura := support.added_behaviors[0].overrides.intensity
	check(is_equal_approx(source.configuration.behaviors.back().parameters.intensity, aura * strength * (1.0 + support.power_bonus * strength))
		and preview.configuration.behaviors.back().parameters.signature() == run.towers.back().effective_configuration.behaviors.back().parameters.signature(),
		"Quarter-strength independent support and committed preview agree")
	check(run.buy_perk("Script") and not run.buy_perk("Script") and run.coins == 45
		and is_equal_approx(source.configuration.behaviors.back().parameters.intensity, aura * (strength + 0.125) * (1.0 + support.power_bonus * (strength + 0.125))),
		"Changing potency recomposes existing enchantments exactly once")
	check(run.buy_perk("Focus") and run.buy_perk("Edge") and run.buy_perk("Tempo")
		and run.coins == 0 and not run.buy_perk("Orbit"), "Four distinct purchases cost 5, 10, 15, 20")
	var snapshot := run.build_snapshot()
	copy = Session.from_build_snapshot(snapshot, run.corpus)
	check(copy != null and copy.build_snapshot() == snapshot and copy.perks == run.perks
		and copy.towers[1].support_bonuses == source.support_bonuses and copy.restart().buff == copy.buff and copy.restart().perks.is_empty(),
		"Restore choices, support and source identities, reset on restart")
	snapshot.perks[1] = "Script"
	check(Session.from_build_snapshot(snapshot, run.corpus) == null, "Reject duplicate perks")
	Fixture.place(run, "TEA", Vector2i(5, 0))
	check(source.bonuses.is_empty() and source.configuration.behaviors.size() == 1
		and support.composition_key() == original, "Invalid extension drops aura without altering catalog")
	copy.coins = 100
	copy.rack = "TE"
	check(copy.start_wave() and not copy.buy_wildcard() and not copy.swap_letter(0, "A")
		and copy.coins == 100, "Shop closed in defense")
	var base := run.definition_for("TEA")
	var attack := TowerConfiguration.resolve(base, {}).behaviors[0].parameters
	var rapid := Fixture.authored_upgrade("RAPID")
	var chilling := Fixture.authored_upgrade("CHILLING")
	var enchanted := TowerConfiguration.resolve(base, {
		Vector2i.RIGHT: rapid, Vector2i.DOWN: chilling}).behaviors[0]
	check(is_equal_approx(enchanted.parameters.interval, attack.interval / (1 + rapid.modifiers.interval * 0.25))
		and is_equal_approx(enchanted.parameters_for("slow").duration,
			attack.duration * chilling.effect_factors.slow.duration * 0.25),
		"Crossed rate and control attachments scale independently")

func _test_opportunity() -> void:
	var run := Fixture.equipped_session()
	check(run.coins == 2, "Fund opening")
	run.coins = 50
	for cost: int in [5, 10, 15, 20]:
		var offers := run.perk_offers()
		var restored := Session.from_build_snapshot(run.build_snapshot(), run.corpus)
		check(offers.size() == 3 and restored.perk_offers() == offers and run.perk_cost() == cost,
			"Restore the exact three choices and price")
		var before := run.coins
		for id: String in Session.Passives.PERKS:
			if id not in offers:
				check(not run.buy_perk(id) and run.coins == before, "Unlisted and owned perks are unavailable")
		check(run.buy_perk(offers[1]) and run.coins == before - cost and offers[1] not in run.perk_offers(),
			"Pay once and remove the selected perk")
	check(run.perk_offers().is_empty() and run.coins == 0, "Four purchases finish the draft")
	var saved := run.build_snapshot()
	saved.perks[0] = "missing"
	check(Session.from_build_snapshot(saved, run.corpus) == null, "Reject invalid draft history")

	run = Fixture.opening_session()
	for i in 3:
		Fixture.place(run, "BANK", Vector2i(i, 0))
	check(run.start_wave(), "Income test starts")
	var combat := run.combat
	combat.award_coins(run.towers[0], 10.5)
	check(combat.coins_earned == 2 and combat.limited, "One producer has a two-coin ceiling")
	check(combat.report.towers[run.towers[0]].coins == 2, "Report only credited income")
	combat.award_coins(run.towers[1], 2)
	combat.award_coins(run.towers[2], 2)
	check(combat.coins_earned == 4, "Multiple producers share the ceiling")
	combat._spawn_remaining = 0
	check(run.step() and combat.coins_earned == 6, "Clear reward bypasses both caps")
	check(run.start_wave() and not combat.limited, "New wave resets limits")
	combat.award_coins(run.towers[0], 0.5)
	check(combat.coins_earned == 7, "Fraction survives without banking excess whole coins")
	var level := LevelDefinition.create(Vector2i(8, 6), [[Vector2i(0, 5), Vector2i(7, 5)]],
		Session.DefaultLevel.waves(), 10, "FIRESTONE", 1, {Vector2i.ZERO: LevelDefinition.Terrain.GOLD},
		-1, -1, "", CampaignBalance.parse("tiers-v8"))
	run = Session.new(level, run.corpus, true, CampaignConfig.authored(level, "Patron"))
	check(Fixture.place(run, "BANK", Vector2i.ZERO).is_empty(),
		"Choose Patron and build on GOLD")
	var copy := Session.from_build_snapshot(run.build_snapshot(), run.corpus)
	check(copy.combat.producer_limit == 3 and copy.combat.pool_limit == 6 and copy.start_wave(),
		"Patron limits survive restoration")
	copy.combat._spawn_remaining = 0
	check(copy.step() and copy.coins == 7, "Enhanced BANK pays up to Patron ceiling plus clear reward")

func _test_development() -> void:
	var old := CampaignBalance.parse("opportunity-v6")
	check(old.fee == 0 and old.slot_power == 0.0 and old.hp_multiplier(1.0) == 4.5, "Retain v6 baseline")
	var run := Fixture.opening_session()
	for index in 4:
		check(Fixture.place(run, "TEA", Vector2i(index, 0)).is_empty(), "Opening placement")
	check(run.coins == 2 and run.free_constructions() == 0, "Opening allowance is four")
	run.coins = 0
	var cell := Vector2i(4, 0)
	check(not Fixture.place(run, "TEA", cell).is_empty() and run.rack == "TEA"
		and run.constructions == 4 and not run.occupancy.has(cell), "Reject unaffordable placement atomically")
	var base := run.towers[0].configuration.behaviors[0].parameters.damage
	var preview := run.preview_upgrade("TEA", Vector2i.ZERO)
	check(run.upgrade("TEA", Vector2i.ZERO).is_empty() and is_equal_approx(preview.behaviors[0].parameters.damage,
		base * (1.0 + run.level.balance.slot_power + run.corpus.upgrade_for("TEA").power_bonus)),
		"Upgrades stay affordable and slot power adds once")
	check(Fixture.upgrade(run, "RAT", Vector2i.ZERO, 0).is_empty()
		and is_equal_approx(run.towers[0].configuration.behaviors[0].parameters.damage,
		base * (1.0 + run.level.balance.slot_power + run.corpus.upgrade_for("RAT").power_bonus)), "Replacement keeps one bonus")
	run.coins = 2
	var copy := Session.from_build_snapshot(run.build_snapshot(), run.corpus)
	var invalid := run.build_snapshot()
	invalid.constructions = 5
	check(Session.from_build_snapshot(invalid, run.corpus) == null, "Reject impossible build counts")
	check(copy.construction_cost() == 1 and Fixture.place(copy, "TEA", cell).is_empty()
		and copy.coins == 1 and copy.constructions == 5, "Restore paid builds")
	check(copy.start_wave(), "Start report")
	copy.combat._spawn_remaining = 0
	var enemy := Fixture.spawn_enemy(copy.combat, copy.level.route_at(0), 0, 0.25)
	check(copy.step() and enemy.hp <= 0 and copy.free_constructions() == copy.level.balance.free_builds,
		"Clear resets construction allowance")
	var report := copy.combat.report
	check(report.leader != null and report.towers[report.leader].kills == 1
		and is_equal_approx(report.total, 0.25), "Attribute only effective damage")
	check(Session.from_build_snapshot(copy.build_snapshot(), run.corpus).combat.report == null,
		"Performance is transient")
