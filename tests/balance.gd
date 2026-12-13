extends SceneTree

const Generator := preload("res://src/level_generator.gd")
const Diagnostics := preload("res://tests/generation_diagnostics.gd")
const Values := preload("res://src/snapshot_values.gd")
const SEEDS := [
	"AIR", "CAT", "BOX", "JAZZ", "FIRE", "TREE",
	"QUIZ", "WATER", "GIZMO", "STONE", "QUEEN", "STREAM",
	"ROCKET", "PUZZLE", "ORANGE", "DIAMOND", "JOURNEY", "LETTERS",
	"JACKPOT", "ELEPHANT", "TREASURE", "BLIZZARD", "MOUNTAIN", "ADVENTURE",
	"QUIZZICAL", "BUTTERFLY", "ASSESSMENT", "TRAMPOLINE", "FIRESTORMS", "BLACKBERRY",
]
# Count multiplier, opening HP multiplier, core, optional final HP multiplier.
const CASES := {
	"base": [1, 1, 20],
	"count": [2, 1, 20],
	"hp": [1, 2, 20],
	"core": [1, 1, 8],
	"hard": [1, 4, 10],
	"mix": [1.5, 3, 10],
	"ramp": [1, 2, 12, 10],
	"steep": [1, 2, 12, 16],
	"curve": [1, 1.5, 15, 6],
	"middle": [1, 1, 15, 8],
}
const PLANS := ["naive", "short", "long", "terrain", "board", "upgrade", "buy", "short_buy"]
var corpus := PlayableCorpus.new()
var sites: Array[Vector2i] = []
var coverage: Dictionary[Vector2i, int] = {}

func _initialize() -> void:
	assert(corpus.corpus_ready)
	assert(not OS.get_cmdline_user_args().is_empty())
	for word: String in SEEDS:
		assert(corpus.seed_word(word) == word, word)
		var generated := Generator.generate(word)
		var level := generated.level
		var topology := Diagnostics.measure(level, generated.score,
			generated.attempts, generated.used_fallback).topology
		for pair in OS.get_cmdline_user_args():
			var policy := pair.get_slice("/", 0)
			assert(policy in ["minimal","naive","strategic","free"])
			var scenario := pair.get_slice("/", 1)
			var data := level.snapshot()
			var params: Array = CASES[scenario]
			data.core = params[2]
			for i in level.wave_count:
				var wave: Dictionary = data.waves[i]
				var hp := float(params[1])
				if params.size() == 4:
					hp = lerpf(hp, params[3], float(i) / (level.wave_count - 1))
				wave.count = roundi(wave.count * params[0])
				wave.hp_scale = Values.encode_float(Values.decode_float(wave.hp_scale) * hp)
			var session := GameSession.new(LevelDefinition.from_snapshot(data), corpus)
			assert(session.level.seed_word == word)
			_rank(session.level, policy == "minimal")
			var row := _play(session, policy)
			if row.is_empty():
				quit(1)
				return
			print("ROW,", pair, ",", word, ",", generated.score, ",", topology, ",", row)
	quit()

func _rank(level: LevelDefinition, entrance: bool) -> void:
	sites.clear()
	coverage.clear()
	for y in level.size.y:
		for x in level.size.x:
			var cell := Vector2i(x, y)
			if not level.is_buildable(cell):
				continue
			sites.append(cell)
			var score := 0
			for i in level.route_count:
				var route := level.route_at(i)
				for j in route.size():
					if route[j].distance_to(Vector2(cell)) <= 2.5:
						score += maxi(0, 6 - j) if entrance else 1
			coverage[cell] = score
	sites.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return coverage[a] > coverage[b])

func _income(s: GameSession, words: PackedStringArray) -> int:
	for word in words:
		for behavior in s.definition_for(word).behaviors:
			if "coins" in behavior.effects:
				return 1
	return 0

func _play(s: GameSession, policy: String) -> String:
	var stats := {"letters": 0, "upgrades": 0, "purchases": 0, "income": 0, "racks": 0, "visible": 0}
	# Keep the winning continuation. Discard all costs and observations from other trials.
	for phase in s.level.wave_count:
		if not s.combat.outcome.is_empty():
			break
		if policy in ["minimal","naive"]:
			_build(s, stats, policy)
			if _fight(s) < 0:
				return ""
			continue
		var checkpoint := s.build_snapshot()
		var best_hp := -1
		var best_pressure := 0
		var prior := stats
		for plan: String in PLANS:
			if plan.ends_with("buy") and (policy == "free" or checkpoint.coins < GameSession.REROLL_COIN_COST):
				continue
			var trial := GameSession.from_build_snapshot(checkpoint, corpus)
			assert(trial != null)
			var totals := prior.duplicate()
			_build(trial, totals, plan)
			var pressure := _fight(trial)
			if pressure < 0:
				return ""
			var hp := trial.combat.core
			if hp > best_hp or (hp == best_hp and pressure < best_pressure):
				best_hp = hp
				best_pressure = pressure
				s = trial
				stats = totals
	assert(not s.combat.outcome.is_empty())
	return "%s,%d,%d,%d,%d,%d,%d,%d,%d,%d,%d,%d" % [s.combat.outcome, s.combat.core,
		s.level.initial_core-s.combat.core, s.towers.size(), stats.upgrades, stats.letters,
		s.combat.coins_earned, s.combat.coins_earned-s.coins, stats.purchases, stats.income, stats.racks, stats.visible]

func _fight(s: GameSession) -> int:
	var started := s.start_wave()
	assert(started)
	var pressure := 0
	for tick in 36000:
		if s.step():
			return pressure
		pressure += s.combat.enemies.size()
	push_error("Wave timeout %s wave %d" % [s.level.seed_word, s.combat.wave])
	return -1

func _build(s: GameSession, stats: Dictionary, policy: String) -> void:
	var fresh := true
	var paid := false
	for action in 2 if policy == "minimal" else 12:
		var hints := s.hints()
		if fresh:
			stats.racks += 1
			stats.income += _income(s, s.rack_words())
			stats.visible += _income(s, hints)
			fresh = false
		if hints.is_empty():
			var cost := s.reroll_cost()
			if policy == "minimal" or (cost > 0 and (paid or not policy.ends_with("buy"))):
				break
			if not s.exchange():
				break
			if cost > 0:
				paid = true
				stats.purchases += 1
			fresh = true
			continue
		var word := hints[0]
		if policy in ["long","short","short_buy"]:
			for option in s.rack_words():
				if (option.length() - word.length()) * (1 if policy == "long" else -1) > 0:
					word = option
		var installed := false
		if policy == "upgrade" and action % 2 == 1:
			for cell in sites:
				if s.upgrade_error(word, cell).is_empty():
					var error := s.upgrade(word, cell)
					assert(error.is_empty())
					stats.upgrades += 1
					installed = true
					break
		if not installed:
			var target := _site(s, word, policy)
			if target.x < 0:
				break
			var before := s.rack.length()
			s.place(word, target)
			assert(s.rack.length() == before - word.length())
		stats.letters += word.length()

func _site(s: GameSession, word: String, policy: String) -> Vector2i:
	var first := Vector2i(-1, -1)
	var checked := 0
	for cell in sites:
		if not s.buildable(cell):
			continue
		if first.x < 0:
			first = cell
		if policy == "terrain":
			if s.level.terrain_at(cell) != LevelDefinition.Terrain.ORDINARY:
				return cell
		elif policy == "board":
			if not s.preview_words(word, cell).is_empty():
				return cell
		else:
			break
		checked += 1
		if checked == 12:
			break
	return first
