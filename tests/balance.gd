extends SceneTree

const Generator := preload("res://src/level_generator.gd")
const Diagnostics := preload("res://tests/generation_diagnostics.gd")
const SEEDS := [
	"AIR", "CAT", "BOX", "JAZZ", "FIRE", "TREE",
	"QUIZ", "WATER", "GIZMO", "STONE", "QUEEN", "STREAM",
	"ROCKET", "PUZZLE", "ORANGE", "DIAMOND", "JOURNEY", "LETTERS",
	"JACKPOT", "ELEPHANT", "TREASURE", "BLIZZARD", "MOUNTAIN", "ADVENTURE",
	"QUIZZICAL", "BUTTERFLY", "ASSESSMENT", "TRAMPOLINE", "FIRESTORMS", "BLACKBERRY",
]
const PLANS := ["naive", "short", "long", "terrain", "board", "upgrade", "buy", "short_buy", \
	"expand"]
var corpus := PlayableCorpus.new()
var sites: Array[Vector2i] = []
var coverage: Dictionary[Vector2i, int] = {}

func _initialize() -> void:
	assert(corpus.corpus_ready)
	assert(not OS.get_cmdline_user_args().is_empty())
	var seeds := SEEDS.duplicate()
	if OS.has_environment("TIERS"):
		seeds.append_array([
			"GUM", "MUG", "NAG", "DIN", "FIX",
			"BIKE", "CHUB", "DOPA", "HOBO", "SOULS",
			"FURZE", "POACH", "BAGEL", "TOILER", "VIOLET",
			"THREAD", "SEINER", "RAVAGES", "SLEEVES", "DURANCE",
			"NATTIER", "BULLSEYE", "PATIENTS", "ENQUIRED", "VOCALIST",
			"AMPERSAND", "VALIANTLY", "FROSTIEST", "RECOUPING", "MOTORISED",
			"SCARECROWS", "PARALYZING", "CONSUMMATE", "HUMORESQUE",
		])
	if OS.has_environment("OPPORTUNITY"):
		seeds.append("AIRCRAFT")
	for word: String in seeds:
		if word.length() < OS.get_environment("MIN_LENGTH").to_int():
			continue
		assert(corpus.seed_word(word) == word, word)
		for pair in OS.get_cmdline_user_args():
			var policy := pair.get_slice("/", 0)
			var rules := CampaignBalance.parse(pair.get_slice("/", 1).get_slice("@", 0))
			if pair.count("/") != 1 or rules == null or policy not in ["minimal","naive","strategic","save","shop","planner","income","upgrade","development","expansion"]:
				push_error("Invalid experiment " + pair)
				quit(1)
				return
			var generated := Generator.generate(word, rules)
			var level := generated.level
			var topology := Diagnostics.measure(level, generated.score,
				generated.attempts, generated.used_fallback).topology
			var setup: CampaignConfig
			if rules.elemental or rules.spec.begins_with(CampaignBalance.DEFAULT):
				var passive := pair.get_slice("@", 1) if "@" in pair else CampaignConfig.STANDARD
				var opening := word
				if pair.count("@") == 2:
					for candidate: String in seeds:
						if candidate.length() == word.length():
							opening = candidate
							break
				setup = CampaignConfig.create(corpus, word, opening, passive, rules, "developer")
				assert(setup != null)
			elif rules.wordplay:
				# Historical policies took the first seeded offer.
				var rng := RandomNumberGenerator.new()
				rng.seed = level.seed ^ 0x42554646
				var ids := GameSession.Passives.BUFFS.keys()
				setup = CampaignConfig.create(corpus, word, word, ids[rng.randi_range(0, ids.size() - 1)], \
					rules, "developer")
			var session := GameSession.new(level, corpus, true, setup)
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
	var damage := PackedStringArray()
	var first_leak := 0
	var stats := {"fees": 0, "peak": 0.0, "share": 0.0,
		"first": 0, "limited": 0, "income_built": false,
		"boards": 0, "swaps": 0, "wild": 0, "letters": 0, "upgrades": 0, "rerolls": 0, "expanded": 0,
		"unused": 0, "unused_slots": 0, "income": 0, "racks": 0, "visible": 0}
	# Keep the winning continuation. Discard all costs and observations from other trials.
	for phase in s.level.wave_count:
		if not s.combat.outcome.is_empty():
			break
		var before := s.combat.core
		var balance := s.coins - s.combat.coins_earned
		if policy in ["minimal","naive","save","shop","income","upgrade","development","expansion"]:
			_build(s, stats, policy)
			if _fight(s) < 0:
				return ""
		else:
			var checkpoint := s.build_snapshot()
			var best_hp := -1
			var best_pressure := 0
			var prior := stats
			var plans := PLANS.duplicate()
			if OS.has_environment("DEVELOPMENT"):
				plans[2] = "development"
			if policy == "planner" and checkpoint.coins:
				plans.append_array(["shop", "wild", "perk"])
			for plan: String in plans:
				if plan == "expand" and (s.level.balance.first == 0 or checkpoint.coins < s.expansion_cost()):
					continue
				if plan.ends_with("buy") and checkpoint.coins < s.level.balance.first + \
					GameSession.REROLL_COIN_COST:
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
		var report := s.combat.report
		stats.peak = report.progress.max()
		stats.share = report.towers[report.leader].damage / report.total if report.leader != null else 0.0
		stats.limited += int(s.combat.limited)
		if not stats.first and balance > s.coins - s.combat.coins_earned:
			stats.first = phase + 1
		var leaks := before - s.combat.core
		damage.append(str(leaks))
		if leaks and not first_leak:
			first_leak = phase + 1
	assert(not s.combat.outcome.is_empty())
	var lost := s.combat.outcome == "lost"
	var guaranteed := (damage.size() - int(lost)) * s.level.balance.reward
	return ",".join([s.combat.outcome, s.combat.core, s.level.initial_core-s.combat.core,
		first_leak, damage.size() if lost else 0, "|".join(damage), s.towers.size(),
		stats.upgrades, stats.letters, guaranteed, s.combat.coins_earned-guaranteed,
		s.level.balance.opening+s.combat.coins_earned-s.coins, s.coins, stats.rerolls, stats.expanded,
		stats.unused, stats.unused_slots, stats.income, stats.racks, stats.visible]) + (
		"," + ",".join([s.buff, stats.boards, stats.swaps, stats.wild, s.perks.size()])
		if s.level.balance.wordplay else ",,%d,0,0,0" % stats.boards) + (
		",%d,%d,%s" % [stats.first, stats.limited, "|".join(s.perks)] if \
			OS.has_environment("OPPORTUNITY") else "") + (
		",%d,%.3f,%.3f" % [stats.fees, stats.peak, stats.share] if OS.has_environment("DEVELOPMENT") \
			else "")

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
	if policy in ["perk", "shop"]:
		for id in ["Tempo", "Focus", "Edge", "Fortune", "Orbit", "Embers", "Echo", "Script"]:
			if s.buy_perk(id):
				break
	var rolls := 0
	if policy == "expand" and s.expand_rack():
		stats.expanded += 1
	for action in 2 if policy == "minimal" else 12:
		var hints := s.hints()
		if fresh:
			stats.racks += 1
			stats.income += _income(s, s.rack_words())
			stats.visible += _income(s, hints)
			fresh = false
		if hints.is_empty():
			if policy in ["shop", "wild"] and s.rack.length() >= 2:
				if policy == "wild" or s.rack.length() == 2:
					if s.buy_wildcard():
						stats.wild += 1
						continue
				elif _swap(s):
					stats.swaps += 1
					continue
			if policy in ["minimal", "save", "expand"] or rolls >= (2 if policy.ends_with("buy") else 1):
				break
			if not s.exchange():
				break
			rolls += 1
			stats.rerolls += 1
			fresh = true
			continue
		var word := hints[0]
		if policy == "income" and not stats.income_built:
			for option in s.rack_words():
				if _income(s, PackedStringArray([option])):
					word = option
					stats.income_built = true
					break
		if policy in ["long","short","short_buy", "expand"]:
			for option in s.rack_words():
				if (option.length() - word.length()) * (1 if policy == "long" else -1) > 0:
					word = option
		var installed := false
		var blocked := not s.can_afford_construction()
		if (policy == "upgrade" and action % 2 == 1) or (policy == "development" and \
			s.free_constructions() == 0) or (blocked and policy != "naive"):
			for cell in sites:
				if s.upgrade_error(word, cell).is_empty():
					var error := s.upgrade(word, cell)
					assert(error.is_empty())
					stats.upgrades += 1
					installed = true
					break
		if not installed:
			if blocked:
				break
			stats.fees += s.construction_cost()
			var target := _site(s, word, policy)
			if target.x < 0:
				break
			var before := s.rack.length()
			s.place(word, target)
			for formed in s.board_words:
				stats.boards += int(target in formed.members)
			assert(s.rack.length() == before - word.length())
		stats.letters += word.length()
	stats.unused += int(s.can_reroll())
	stats.unused_slots += int(s.can_expand_rack())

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
		elif policy in ["board", "shop"]:
			if not s.preview_words(word, cell).is_empty():
				return cell
		else:
			break
		checked += 1
		if checked == 12:
			break
	return first

func _swap(s: GameSession) -> bool:
	if s.coins < s.level.balance.swap:
		return false
	for word in s.corpus._rescue_words:
		var missing := GameSession._missing_letters(s.rack, word)
		if missing.length() == 1:
			for i in s.rack.length():
				if GameSession.remainder(s.rack.erase(i, 1) + missing, word) != "!":
					return s.swap_letter(i, missing)
	return false
