extends SceneTree

const Session := preload("res://src/session.gd")
const Fixture := preload("res://tests/game_fixture.gd")
var failures := 0

func check(condition: bool, description: String) -> void:
	if not condition:
		failures += 1
		printerr("FAIL session: " + description)

func _initialize() -> void:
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
	var spelling := Fixture.create_session("RAFTAIMTEA")
	spelling.catalog.erase("RAT")
	check(spelling.place("RAFT", Vector2i(0, 0)) == "", "First board-word member")
	check(spelling.place("AIM", Vector2i(1, 0)) == "", "Second board-word member")
	var previews := spelling.preview_words("TEA", Vector2i(2, 0))
	check(previews.size() == 1 and previews[0]["text"] == "RAT", "Hover previews RAT")
	check(spelling.board_words.is_empty() and spelling.rack == "TEA", "Preview leaves state untouched")
	check(spelling.place("TEA", Vector2i(2, 0)) == "", "Third board-word member")
	check(spelling.board_words.size() == 1, "Placement recognizes the previewed word")
	check(is_equal_approx(spelling.towers[0].bonuses["damage"], 0.12), "Enchantments reach combat data")
	check_upgrades(spelling)
	check(spelling.start_wave() and not spelling.start_wave(), "Cannot start a wave twice")
	spelling.rack = "FIRE"
	check(spelling.place("FIRE", Vector2i(3, 0)) != "" and spelling.rack == "FIRE", "Combat blocks construction")
	check(not spelling.exchange(), "Combat blocks exchange")
	check_rack_purchases()
	check_wave_income()
	quit(failures)

func check_rack_purchases() -> void:
	var session := Fixture.opening_session()
	var original := session.rack
	var random_state := session.rng.state
	check(not session.expand_rack() and session.rack == original
		and session.rack_capacity == Session.BASE_RACK_CAPACITY and session.rng.state == random_state,
		"Unaffordable expansion keeps letters, capacity and random state")
	check(session.reroll_cost() == 0 and session.exchange() and session.coins == 0,
		"The baseline free reroll is available without economic investment")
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
	check(session.exchange() and session.start_wave(), "Bank test enters combat after using the free reroll")
	check(Fixture.advance(session, 7200), "Bank test wave finishes within the tick budget")
	check(not session.combat.active and session.combat.outcome.is_empty() and income > 0
		and session.coins == income and session.reroll_cost() == 0,
		"A cleared wave deposits the bank's income and resets the free allowance")
	check(session.exchange() and session.coins == income, "Free reroll preserves earned coins")
	check(not session.step() and session.coins == income, "Stepping between waves does not repay income")

func check_upgrades(session: GameSession) -> void:
	session.dictionary["RAPID"] = true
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
		and is_equal_approx(tower.bonuses["damage"], 0.12), "Upgrades preserve the base word and board enchantment")
	var replaced_damage := tower.configuration.behaviors[0].parameters.damage
	session.rack = "ART"
	check(session.place("ART", Vector2i(4, 1)) == "" and tower.upgrades[0].word == "FIRE"
		and tower.configuration.behaviors[0].parameters.damage == replaced_damage, "Board reconciliation preserves upgrades without compounding power")
	session.rack = "ART"
	session.combat.active = true
	check(session.upgrade("ART", cell, 0) != "" and session.preview_upgrade("ART", cell, 0) == null
		and session.rack == "ART" and tower.upgrades[0].word == "FIRE", "Combat blocks upgrades and replacements")
	session.combat.active = false
