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
	quit(failures)
