extends SceneTree

const Session := preload("res://src/session.gd")

func _initialize() -> void:
	var session := Session.new()
	var words: Dictionary = session.catalog
	if words.size() < 550 or words.size() > 600:
		push_error("Expected 500 frequent entries and 50–100 curated entries.")
		quit(1)
		return
	for representative: String in ["POISON", "FART", "FIRE", "BLIZZARD", "SNIPER", "HARPOON", "TRAMPOLINE", "RAT", "AIM", "RAFT", "REALLY", "STORM", "ARROW", "FAST", "SWARM", "VOLCANO", "BOMB", "LASER", "ECHO", "HOT", "ROT"]:
		if not words.has(representative):
			push_error("Missing representative word " + representative)
			quit(1)
			return
	var fallback: Dictionary = words["REALLY"]
	if fallback["effects"] != ["physical"] or fallback["delivery"] != "projectile" or fallback["modifier"] != "":
		push_error("REALLY should be an ordinary tower.")
		quit(1)
		return
	print("catalog_test: %d compatible Scrabble-scored entries" % words.size())
	quit()
