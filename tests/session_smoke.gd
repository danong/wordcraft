extends SceneTree

const Session := preload("res://src/session.gd")

func _initialize() -> void:
	var session := Session.new(42, true)
	var combat := session.combat
	for wave: int in range(1, 11):
		for cell: Vector2i in [Vector2i(10, 5), Vector2i(10, 6), Vector2i(10, 7), Vector2i(11, 5), Vector2i(11, 7), Vector2i(12, 5), Vector2i(12, 7), Vector2i(9, 7), Vector2i(8, 6), Vector2i(8, 7), Vector2i(8, 8), Vector2i(12, 8), Vector2i(13, 5), Vector2i(13, 7), Vector2i(9, 8), Vector2i(10, 8), Vector2i(11, 8), Vector2i(7, 6), Vector2i(6, 6), Vector2i(6, 8)]:
			if not session.buildable(cell):
				continue
			var best := ""
			for word: String in session.catalog:
				if (best.is_empty() or float(Session.score(word)) / word.length() > float(Session.score(best)) / best.length()) and session.word_error(word).is_empty():
					best = word
			if best.is_empty():
				break
			session.place(best, cell)
		combat.start_wave()
		for tick: int in range(7200):
			session.step()
			if not combat.active:
				break
		print("Wave %02d, core %02d, towers %02d" % [wave, combat.core, session.towers.size()])
		if combat.active or combat.outcome == "lost":
			quit(1)
			return
	quit(0 if combat.outcome == "won" else 1)
