extends SceneTree

const Session := preload("res://src/session.gd")

func _initialize() -> void:
	var session := Session.new()
	var words: Dictionary = session.catalog
	if words.is_empty() or session.dictionary.size() < 10000:
		push_error("Expected a semantic catalog and a broad playable dictionary.")
		quit(1)
		return
	for everyday: String in ["BAKED", "WALKING", "COLOR", "COLOUR"]:
		if session.definition_for(everyday).is_empty():
			push_error("Missing everyday dictionary word " + everyday)
			quit(1)
			return
	if not session.definition_for("ZZZZZXQZZ").is_empty():
		push_error("Invented word accepted.")
		quit(1)
		return
	for playable: String in session.hints():
		if Session.remainder(session.rack, playable) == "!":
			push_error("Hint requires unavailable tiles.")
			quit(1)
			return
	var found_standard := false
	for candidate: String in session.dictionary:
		if candidate.length() <= 10 and not words.has(candidate):
			session.rack = candidate
			var rule := session.definition_for(candidate)
			found_standard = rule.get("standard", false) and rule["score"] == Session.score(candidate)
			found_standard = found_standard and session.place(candidate, Vector2i(0, 0)).is_empty()
			found_standard = found_standard and session.towers[0]["definition"] == rule
			break
	if not found_standard:
		push_error("Dictionary-only word did not produce a standard tower.")
		quit(1)
		return
	for representative: String in ["POISON", "FART", "FIRE", "BLIZZARD", "SNIPER", "HARPOON", "TRAMPOLINE", "RAT", "AIM", "RAFT", "REALLY", "STORM", "ARROW", "FAST", "SWARM", "VOLCANO", "BOMB", "LASER", "ECHO", "HOT", "ROT"]:
		if not session.dictionary.has(representative):
			push_error("Missing representative word " + representative)
			quit(1)
			return
	var fallback := session.definition_for("REALLY")
	if fallback["effects"] != ["physical"] or fallback["delivery"] != "projectile" or fallback["modifier"] != "":
		push_error("REALLY should be an ordinary tower.")
		quit(1)
		return
	print("catalog_test: %d compatible Scrabble-scored entries" % words.size())
	quit()
