extends SceneTree

const Words := preload("res://src/board_words.gd")

func _initialize() -> void:
	var cells: Dictionary = {}
	var catalog := {"RAT": {"delivery": "projectile", "effects": ["physical"], "modifier": ""}}
	for pair: Array in [[Vector2i(0, 1), "RAFT"], [Vector2i(1, 1), "AIM"], [Vector2i(2, 1), "TEA"], [Vector2i(1, 0), "RAFT"], [Vector2i(1, 2), "TEA"]]:
		cells[pair[0]] = {"definition": {"word": pair[1]}}
	var words := Words.scan(cells, func(word: String) -> Dictionary: return catalog.get(word, {}))
	Words.reconcile(cells, words)
	Words.reconcile(cells, words)
	if words.size() != 2 or not is_equal_approx(cells[Vector2i(1, 1)]["bonuses"].get("damage", 0.0), 0.24):
		push_error("Crossed maximal words should stack only once per axis.")
		quit(1)
		return
	cells[Vector2i(3, 1)] = {"definition": {"word": "EAT"}}
	words = Words.scan(cells, func(word: String) -> Dictionary: return catalog.get(word, {}))
	Words.reconcile(cells, words)
	if words.size() != 1 or not cells[Vector2i(0, 1)]["bonuses"].is_empty():
		push_error("Invalid extension should remove the previous word's bonuses.")
		quit(1)
		return
	quit()
