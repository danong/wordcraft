extends SceneTree

const Fixture := preload("res://tests/game_fixture.gd")
const Session := preload("res://src/session.gd")
func _initialize() -> void:
	quit(0 if _production_replay() else 1)

func _production_replay() -> bool:
	var session := Session.new(Fixture.authored_level())
	var replay := Session.new(Fixture.authored_level())
	if not session.corpus_ready or not replay.corpus_ready:
		push_error("Production replay could not load the corpus.")
		return false
	# Empty racks refill before the seeded replay.
	for run: Session in [session, replay]:
		Fixture.configure(run, "", run.reroll_cost())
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

