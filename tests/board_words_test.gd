extends SceneTree

const Fixture := preload("res://tests/game_fixture.gd")
const Words := preload("res://src/board_words.gd")

func _initialize() -> void:
	var cells: Dictionary[Vector2i, TowerInstance] = {}
	var session := Fixture.opening_session()
	for pair: Array in [[Vector2i(0, 1), "RAFT"], [Vector2i(1, 1), "AIM"], [Vector2i(2, 1), "TEA"], \
		[Vector2i(1, 0), "RAFT"], [Vector2i(1, 2), "TEA"]]:
		cells[pair[0]] = TowerInstance.new(pair[0], session.definition_for(pair[1]))
	var center := cells[Vector2i(1, 1)]
	var left := cells[Vector2i(0, 1)]
	var base_damage := center.configuration.behaviors[0].parameters.damage
	var base_left_damage := left.configuration.behaviors[0].parameters.damage
	var words := Words.scan(cells, session.definition_for, Vector2i(-1, -1), true)
	Words.reconcile(cells, words)
	Words.reconcile(cells, words)
	if words.size() != 2 or not is_equal_approx(center.configuration.behaviors[0].parameters.damage, \
		base_damage * (1.0 + session.corpus.upgrade_for("RAT").power_bonus * 0.5)):
		push_error("Crossed maximal words should stack only once per axis.")
		quit(1)
		return
	cells[Vector2i(3, 1)] = TowerInstance.new(Vector2i(3, 1), session.definition_for("EAT"))
	words = Words.scan(cells, session.definition_for, Vector2i(-1, -1), true)
	Words.reconcile(cells, words)
	if words.size() != 1 or not is_equal_approx(left.configuration.behaviors[0].parameters.damage, \
		base_left_damage):
		push_error("Invalid extension should remove the previous word's bonuses.")
		quit(1)
		return
	quit()
