extends SceneTree

const Session := preload("res://src/session.gd")
var failures := 0

func check(condition: bool, description: String) -> void:
	if not condition:
		failures += 1
		push_error(description)

func _initialize() -> void:
	var session := Session.new(42, true)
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
	var spelling := Session.new(42, true)
	spelling.catalog.erase("RAT")
	spelling.rack = "RAFTAIMTEA"
	check(spelling.place("RAFT", Vector2i(0, 0)) == "", "First board-word member")
	check(spelling.place("AIM", Vector2i(1, 0)) == "", "Second board-word member")
	var previews := spelling.preview_words("TEA", Vector2i(2, 0))
	check(previews.size() == 1 and previews[0]["text"] == "RAT", "Hover previews RAT")
	check(spelling.board_words.is_empty() and spelling.rack == "TEA", "Preview leaves state untouched")
	check(spelling.place("TEA", Vector2i(2, 0)) == "", "Third board-word member")
	check(spelling.board_words.size() == 1, "Placement recognizes the previewed word")
	check(is_equal_approx(spelling.towers[0]["bonuses"]["damage"], 0.12), "Enchantments reach combat data")
	check(spelling.start_wave() and not spelling.start_wave(), "Cannot start a wave twice")
	spelling.rack = "FIRE"
	check(spelling.place("FIRE", Vector2i(3, 0)) != "" and spelling.rack == "FIRE", "Combat blocks construction")
	check(not spelling.exchange(), "Combat blocks exchange")
	quit(failures)
