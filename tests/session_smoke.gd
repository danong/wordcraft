extends SceneTree

const Fixture := preload("res://tests/game_fixture.gd")
const Session := preload("res://src/session.gd")
const CATALOG_TOWER_COUNTS: Array[int] = [3, 5, 6, 8, 10, 12, 14, 16, 17, 17]
const FIXTURE_TOWER_COUNTS: Array[int] = [2, 3, 4, 5, 6, 7, 8, 9, 10, 11]
const DEFENSE_CELLS: Array[Vector2i] = [
	Vector2i(10, 5), Vector2i(10, 6), Vector2i(10, 7), Vector2i(11, 5),
	Vector2i(11, 7), Vector2i(12, 5), Vector2i(12, 7), Vector2i(9, 7),
	Vector2i(8, 6), Vector2i(8, 7), Vector2i(8, 8), Vector2i(12, 8),
	Vector2i(13, 5), Vector2i(13, 7), Vector2i(9, 8), Vector2i(10, 8),
	Vector2i(11, 8), Vector2i(7, 6), Vector2i(6, 6), Vector2i(6, 8),
]

func _initialize() -> void:
	var fixture := "--fixture" in OS.get_cmdline_user_args()
	var session := Fixture.opening_session() if fixture else Session.new()
	if session.catalog.is_empty():
		push_error("Session smoke could not load the catalog.")
		quit(1)
		return
	var tower_counts := FIXTURE_TOWER_COUNTS if fixture else CATALOG_TOWER_COUNTS
	for wave: int in range(1, 11):
		_build_defenses(session)
		_run_wave(session)
		print("Wave %02d, core %02d, towers %02d" % [wave, session.combat.core, session.towers.size()])
		if session.combat.active or session.combat.outcome == "lost":
			quit(1)
			return
		var expected_core := 15 if fixture and wave == 10 else 20
		if session.combat.core != expected_core or session.towers.size() != tower_counts[wave - 1]:
			push_error("Seed 42 replay diverged on wave %d." % wave)
			quit(1)
			return
	if session.combat.outcome != "won":
		quit(1)
		return
	var empty_board := Fixture.opening_session() if fixture else Session.new()
	for wave: int in range(4):
		_run_wave(empty_board)
		if empty_board.combat.outcome == "lost":
			break
	print("Undefended core after wave %d: %s" % [empty_board.combat.wave, empty_board.combat.outcome])
	quit(0 if empty_board.combat.outcome == "lost" and empty_board.combat.wave == 3 else 1)

func _run_wave(session: Session) -> void:
	session.start_wave()
	for tick: int in range(7200):
		if not session.combat.active:
			break
		session.step()

func _build_defenses(session: Session) -> void:
	for cell: Vector2i in DEFENSE_CELLS:
		if not session.buildable(cell):
			continue
		var best := ""
		var best_ratio := 0.0
		for word: String in session.catalog:
			var ratio := float(session.catalog[word].entry.score) / word.length()
			if ratio > best_ratio and session.word_error(word).is_empty():
				best = word
				best_ratio = ratio
		if best.is_empty():
			break
		session.place(best, cell)
