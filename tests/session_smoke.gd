extends SceneTree

const Fixture := preload("res://tests/game_fixture.gd")
const Session := preload("res://src/session.gd")
const FIXTURE_TOWER_COUNTS: Array[int] = [2, 3, 4, 5, 6, 7, 8, 9, 10, 11]
const DEFENSE_CELLS: Array[Vector2i] = [
	Vector2i(10, 5), Vector2i(10, 6), Vector2i(10, 7), Vector2i(11, 5),
	Vector2i(11, 7), Vector2i(12, 5), Vector2i(12, 7), Vector2i(9, 7),
	Vector2i(8, 6), Vector2i(8, 7), Vector2i(8, 8), Vector2i(12, 8),
	Vector2i(13, 5), Vector2i(13, 7), Vector2i(9, 8), Vector2i(10, 8),
	Vector2i(11, 8), Vector2i(7, 6), Vector2i(6, 6), Vector2i(6, 8),
]

func _initialize() -> void:
	quit(0 if _fixture_victory() and _production_replay() else 1)

func _fixture_victory() -> bool:
	var session := Session.new(Session.DefaultLevel.create(CampaignBalance.parse("original-v3")), \
		Fixture.local_corpus())
	for wave: int in range(1, 11):
		_build_defenses(session)
		_run_wave(session)
		print("Wave %02d, core %02d, towers %02d" % [wave, session.combat.core, session.towers.size()])
		var expected_core := 18 if wave == 10 else 20
		if session.combat.active or session.combat.outcome == "lost" \
				or session.combat.core != expected_core or session.towers.size() != FIXTURE_TOWER_COUNTS[wave \
					- 1]:
			push_error("Seed 42 fixture replay diverged on wave %d." % wave)
			return false
	return session.combat.outcome == "won"

func _production_replay() -> bool:
	var session := Session.new(Fixture.legacy_level())
	var replay := Session.new(Fixture.legacy_level())
	if not session.corpus_ready or not replay.corpus_ready:
		push_error("Production replay could not load the corpus.")
		return false
	# A rack without any constructible word still refills to a playable rack.
	for run: Session in [session, replay]:
		Fixture.configure(run, "QQQQQQQQQ", 4)
		run.refill()
		if run.rack.length() != run.rack_capacity or run.rack_words().is_empty():
			push_error("Production refill did not rescue an unplayable rack.")
			return false
	for wave in range(1, 3):
		if session.rack != replay.rack or not session.exchange() or not replay.exchange():
			push_error("Seed 42 production draw diverged before wave %d." % wave)
			return false
		_run_wave(session)
		_run_wave(replay)
		if session.rack != replay.rack or session.rng.state != replay.rng.state \
				or session.combat.core != replay.combat.core or session.combat.outcome != \
					replay.combat.outcome \
				or session.combat.active or session.combat.wave != wave:
			push_error("Seed 42 production replay diverged on wave %d." % wave)
			return false
	print("Undefended production core after wave %d: %s" % [session.combat.wave, \
		session.combat.outcome])
	return session.combat.outcome == "lost"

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
