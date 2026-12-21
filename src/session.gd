class_name GameSession
extends RefCounted

signal reaction_discovered(event: Combat.Reaction)

const Tutorial := preload("res://src/tutorial_campaign.gd")
const ElementRules := preload("res://src/elemental_rules.gd")
const RULESET := 12
const Passives := preload("res://src/passives.gd")

signal checkpoint_requested
signal finished
signal words_committed(tower_word: String, upgrade_word: String, enchanted_words: PackedStringArray)

const Values := preload("res://src/snapshot_values.gd")
const BoardWords := preload("res://src/board_words.gd")
const CombatRuntime := preload("res://src/combat.gd")
const WordRules := preload("res://src/word_rules.gd")
const POINTS := WordRules.POINTS
const DefaultLevel := preload("res://src/default_level.gd")
const BASE_RACK_CAPACITY := LevelDefinition.STARTING_RACK_CAPACITY
const MAX_RACK_CAPACITY := PlayableCorpus.MAX_INDEX_LENGTH
const FIRST_REROLLS_PER_BUILD := 1
const REROLL_COIN_COST := 5
const EXPANSION_COIN_COST := 12
const BAG := "AAAAAAAAABBCCDDDDEEEEEEEEEEEEFFGGGHHIIIIIIIIIJKLLLLMMNNNNNNOOOOOOOOPPQRRRRRRSSSSTTTTTTUUUUVVWWXYYZ"

var corpus: PlayableCorpus
var catalog: Dictionary[String, TowerDefinition]:
	get: return corpus.catalog
var dictionary: Dictionary:
	get: return corpus.dictionary
var corpus_ready: bool:
	get: return corpus.corpus_ready
var rack := ""
var rack_capacity := BASE_RACK_CAPACITY
var elemental_rules: ElementRules
var published := false
var coins := 0

var tutorial_step := 0
var is_tutorial: bool:
	get: return config != null and config.mode == "tutorial"

var constructions := 0
var towers: Array[TowerInstance] = []
var occupancy: Dictionary[Vector2i, TowerInstance] = {}
var board_words: Array[Dictionary] = []
var level: LevelDefinition:
	get: return _level
var _level: LevelDefinition
var exchanges := FIRST_REROLLS_PER_BUILD
var combat := CombatRuntime.new()
var rng := RandomNumberGenerator.new()

var config: CampaignConfig:
	get: return _config
var _config: CampaignConfig
var buff: String:
	get: return config.passive if config != null else ""
var perks: Array[String] = []
var _effects := {}

func buff_description(id: String) -> String:
	return Passives.buff_entry(id, level.balance)[0]

func perk_offers() -> Array[String]:
	if perk_cost() < 0:
		return []
	var pool: Array[String] = []
	pool.assign(Passives.PERKS.keys())
	for owned in perks:
		pool.erase(owned)
	if not level.balance.draft:
		return pool
	var random := RandomNumberGenerator.new()
	random.seed = level.seed ^ (0x5045524b + perks.size())
	var choices: Array[String] = []
	for i in mini(3, pool.size()):
		choices.append(pool.pop_at(random.randi_range(0, pool.size() - 1)))
	return choices

func _apply_passives() -> void:
	var rules := level.balance
	_effects = Passives.effects(buff, perks, rules)
	_effects["slot_power"] = rules.slot_power
	combat.producer_limit = rules.producer
	combat.pool_limit = rules.pool
	if rules.producer > 0:
		combat.producer_limit += int(_effects.get("producer", 0))
	if rules.pool > 0:
		combat.pool_limit += int(_effects.get("pool", 0))

func perk_cost() -> int:
	return Passives.COSTS[perks.size()] if perks.size() < Passives.COSTS.size() else -1

func buy_perk(id: String) -> bool:
	var cost := perk_cost()
	if not can_build() or buff.is_empty() or cost < 0 or coins < cost or id not in perk_offers():
		return false
	coins -= cost
	perks.append(id)
	_apply_passives()
	for tower in towers:
		tower.passives = _effects
	_refresh_words()
	checkpoint_requested.emit()
	return true

func buy_wildcard() -> bool:
	if not level.balance.wordplay or not can_build() or coins < level.balance.wildcard or rack.length() >= rack_capacity:
		return false
	coins -= level.balance.wildcard
	rack += "?"
	checkpoint_requested.emit()
	return true

func swap_letter(index: int, letter: String) -> bool:
	if not level.balance.wordplay or not can_build() or coins < level.balance.swap or index < 0 or index >= rack.length():
		return false
	if letter.length() != 1 or letter < "A" or letter > "Z" or rack[index] == letter:
		return false
	coins -= level.balance.swap
	rack = rack.erase(index, 1).insert(index, letter)
	checkpoint_requested.emit()
	return true

func _init(definition: LevelDefinition = null, shared_corpus: PlayableCorpus = null,
		initialize_rack := true, setup: CampaignConfig = null) -> void:
	_config = setup
	_level = definition if definition != null else DefaultLevel.create()
	assert(setup == null or (setup.challenge == level.seed_word and setup.balance.spec == level.balance.spec))
	assert(level.is_valid, "GameSession requires a valid level.")
	if level.balance.elemental:
		elemental_rules = ElementRules.new()
		elemental_rules.influence = level.balance.influence
	coins = level.balance.opening
	_apply_passives()
	rng.seed = level.rack_seed
	var routes: Array[PackedVector2Array] = []
	var waves: Array[LevelDefinition.Wave] = []
	for index: int in level.route_count:
		routes.append(level.route_at(index))
	for index: int in level.wave_count:
		waves.append(level.wave_at(index))
	combat.setup(routes, level.combat_seed, waves, level.initial_core)
	corpus = shared_corpus if shared_corpus != null else PlayableCorpus.new()
	if corpus_ready and initialize_rack:
		rack = config.opening if config != null else level.opening_letters
		if is_tutorial:
			rack = Tutorial.RACKS[0]
		else:
			refill(false, not level.seed_word.is_empty())

func restart() -> GameSession:
	var setup := config
	if setup != null and setup.mode == "official":
		setup = CampaignConfig.create(corpus, setup.challenge, setup.opening, setup.passive, setup.balance, "practice")
	return GameSession.new(level, corpus, true, setup)

static func normalize(raw: String) -> String:
	return WordRules.normalize(raw)

static func score(raw: String) -> int:
	return WordRules.score(raw)

static func remainder(letters: String, word: String) -> String:
	for letter: String in word:
		var index := letters.find(letter)
		if index < 0:
			index = letters.find("?")
		if index < 0:
			return "!"
		letters = letters.erase(index, 1)
	return letters

func refill(offer_specialist := false, preserve_letters := false) -> void:
	if level.balance.random_racks:
		_fill_random()
		return
	var retained := rack.length()
	while rack.length() < rack_capacity:
		_draw_letter()
	if offer_specialist:
		_offer_specialist(retained)
	if preserve_letters or not rack_words().is_empty():
		return
	var options := PackedStringArray()
	var fewest := rack_capacity + 1
	var existing := rack.left(retained)
	var rescue := corpus._rescue_words if not corpus._rescue_words.is_empty() else corpus._seed_words
	for word: String in rescue:
		var missing := _missing_letters(existing, word).length()
		if missing < fewest:
			fewest = missing
			options.clear()
		if missing == fewest:
			options.append(word)
	if not options.is_empty():
		_insert_word(options[rng.randi_range(0, options.size() - 1)], retained)

func _fill_random() -> void:
	if not rack.is_empty():
		while rack.length() < rack_capacity:
			_draw_letter()
		return
	var common := corpus.common_words()
	for attempt in 16:
		rack = ""
		while rack.length() < rack_capacity:
			_draw_letter()
		if covers_five(rack, common):
			return
	# Bound retries even for a small fixture vocabulary.
	var options := PackedStringArray()
	for word: String in common:
		if word.length() <= rack_capacity:
			options.append(word if word.length() >= 5 else word + word)
	if not options.is_empty():
		_insert_word(options[rng.randi_range(0, options.size() - 1)], 0)

static func covers_five(letters: String, words: PackedStringArray) -> bool:
	# Any two playable words spend at least six tiles.
	var short := PackedStringArray()
	for word: String in words:
		var left := remainder(letters, word)
		if left == "!":
			continue
		if word.length() >= 5:
			return true
		short.append(word)
		for other: String in short:
			if remainder(left, other) != "!":
				return true
	return false

func _draw_letter() -> void:
	var pool := "AEIOU" if not level.balance.random_racks and rack.length() % 3 == 0 else BAG
	rack += pool[rng.randi_range(0, pool.length() - 1)]

func _offer_specialist(retained: int) -> void:
	var vacancies := rack_capacity - retained
	if vacancies <= 0:
		return
	var existing := rack.left(retained)
	var options := PackedStringArray()
	for word: String in corpus._specialists:
		if _missing_letters(existing, word).length() <= vacancies:
			options.append(word)
	if not options.is_empty():
		_insert_word(options[rng.randi_range(0, options.size() - 1)], retained)

static func _missing_letters(letters: String, word: String) -> String:
	var missing := ""
	for letter: String in word:
		var index := letters.find(letter)
		if index < 0:
			missing += letter
		else:
			letters = letters.erase(index, 1)
	return missing

func _insert_word(word: String, retained: int) -> void:
	# Match copies in rack order so retained tiles satisfy the word first.
	var slots: Array[int] = []
	var fresh: Array[int] = []
	var missing := word
	for index: int in rack.length():
		var match_index := missing.find(rack[index])
		if match_index >= 0:
			missing = missing.erase(match_index, 1)
		elif index >= retained:
			fresh.append(index)
		else:
			slots.append(index)
	for letter: String in missing:
		var pool := fresh if not fresh.is_empty() else slots
		var index: int = pool.pop_at(rng.randi_range(0, pool.size() - 1))
		rack = rack.erase(index, 1).insert(index, letter)

func can_build() -> bool:
	return corpus_ready and not combat.active and combat.outcome.is_empty()

func publish(raw: String) -> bool:
	if not level.balance.elemental or published or not can_build() or not word_error(raw).is_empty():
		return false
	var word := normalize(raw)
	rack = remainder(rack, word)
	coins += score(word)
	published = true
	checkpoint_requested.emit()
	return true

func start_wave() -> bool:
	if not can_build() or combat.wave >= level.wave_count:
		return false
	if is_tutorial:
		tutorial_step = 4 if combat.wave > 0 else 3
	checkpoint_requested.emit()
	if level.balance.elemental:
		coins += rack.length()
		rack = ""
	combat.start_wave(towers)
	return combat.active

func step() -> bool:
	if not combat.active:
		return false
	var previous_earnings := combat.coins_earned
	combat.step(1.0 / 60.0, towers)
	if not combat.active and combat.outcome != "lost":
		combat.coins_earned += level.balance.reward
	coins += combat.coins_earned - previous_earnings
	if combat.active:
		return false
	combat.attacks.clear()
	if combat.outcome.is_empty():
		if is_tutorial:
			rack = Tutorial.RACKS[combat.wave]
			while rack.length() < rack_capacity:
				_draw_letter()
		else:
			refill(combat.wave % 2 == 0)
		constructions = 0
		published = false
		exchanges = FIRST_REROLLS_PER_BUILD
		checkpoint_requested.emit()
	else:
		finished.emit()
	return true

func reroll_cost() -> int:
	if level.balance.elemental:
		return 10
	return level.balance.first if exchanges > 0 else REROLL_COIN_COST

func can_reroll() -> bool:
	return can_build() and coins >= reroll_cost() and (not level.balance.elemental or exchanges > 0)

func exchange() -> bool:
	if not can_reroll():
		return false
	coins -= reroll_cost()
	if exchanges > 0:
		exchanges -= 1
	rack = ""
	refill(true)
	checkpoint_requested.emit()
	return true

func expansion_cost() -> int:
	return EXPANSION_COIN_COST

func rack_at_capacity_limit() -> bool:
	return rack_capacity >= MAX_RACK_CAPACITY

func can_expand_rack() -> bool:
	return can_build() and not rack_at_capacity_limit() and coins >= expansion_cost()

func expand_rack() -> bool:
	if not can_expand_rack():
		return false
	coins -= expansion_cost()
	rack_capacity += 1
	_draw_letter()
	checkpoint_requested.emit()
	return true

func definition_for(word: String, remember := true) -> TowerDefinition:
	var original := corpus.definition_for(word, remember)
	if original == null and elemental_rules and word in ElementRules.LEGENDS:
		original = preload("res://src/semantic_catalog.gd").standard(word, score(word))
	if original == null or elemental_rules == null:
		return original
	var result := TowerDefinition.new()
	result.entry = original.entry
	result.upgrade = UpgradeDefinition.with_power(word, original.entry.score, 0.0)
	result.elemental_rules = elemental_rules
	result.behaviors = [ElementRules.attack(ElementRules.resolve(elemental_rules.identity(word)))]
	return result

func tower_at(cell: Vector2i) -> TowerInstance:
	return occupancy.get(cell)

func rack_words() -> PackedStringArray:
	if rack.contains("?"):
		var playable := PackedStringArray()
		for signature in corpus._rack_signatures:
			if signature.length() <= rack.length() and remainder(rack, signature) != "!":
				playable.append_array(corpus._rack_index[signature])
		return playable
	var letters: Array[String] = []
	letters.assign(rack.split(""))
	letters.sort()
	var matches: Array[String] = []
	_find_rack_words(letters, 0, "", matches)
	return PackedStringArray(matches)

func _find_rack_words(letters: Array[String], start: int, prefix: String, matches: Array[String]) -> void:
	var previous := ""
	for index: int in range(start, letters.size()):
		var letter := letters[index]
		if letter == previous:
			continue
		previous = letter
		var signature := prefix + letter
		# Skip the subtree unless the dictionary contains a word with this sorted prefix.
		var first := corpus._rack_signatures.bsearch(signature)
		if first == corpus._rack_signatures.size() or not corpus._rack_signatures[first].begins_with(signature):
			continue
		if corpus._rack_signatures[first] == signature:
			matches.append_array(corpus._rack_index[signature])
		_find_rack_words(letters, index + 1, signature, matches)

func hints() -> Array[String]:
	var options: Array[String] = []
	options.assign(rack_words())
	options.sort_custom(func(a: String, b: String) -> bool:
		var rank_a := catalog[a].entry.zipf if catalog.has(a) else 0.0
		var rank_b := catalog[b].entry.zipf if catalog.has(b) else 0.0
		return a < b if rank_a == rank_b else rank_a > rank_b
	)
	return options.slice(0, 4)

func word_error(raw: String) -> String:
	var word := normalize(raw)
	if raw.strip_edges().length() < 3:
		return "Use at least 3 letters."
	if not dictionary.has(word) and not (elemental_rules and word in ElementRules.LEGENDS):
		return "Not in the wordcraft dictionary."
	if remainder(rack, word) == "!":
		return "The rack lacks the required letters."
	return ""

func buildable(cell: Vector2i) -> bool:
	return level.is_buildable(cell) and not occupancy.has(cell)

func free_constructions() -> int:
	var rules := level.balance
	return maxi(0, (rules.initial if combat.wave == 0 else rules.free_builds) - constructions)

func construction_cost() -> int:
	return level.balance.fee if free_constructions() == 0 else 0

func can_afford_construction() -> bool:
	return coins >= construction_cost()

func place(raw: String, cell: Vector2i) -> String:
	if not can_build():
		return "Build between waves."
	var error := word_error(raw)
	if not error.is_empty():
		return error
	if not buildable(cell):
		return "Choose an empty cell off the paths."
	var word := normalize(raw)
	var price := construction_cost()
	if not can_afford_construction():
		if level.balance.elemental:
			return "Build · %d Ink" % price
		return "Build · %d coin" % price if price == 1 else "Build · %d coins" % price
	coins -= price
	constructions += 1
	var tower := _placement_tower(word, cell)
	rack = remainder(rack, word)
	occupancy[cell] = tower
	towers.append(tower)
	board_words = _words_after_placement(occupancy, cell)
	BoardWords.reconcile(occupancy, board_words)
	TowerConfiguration.refresh_support(towers)
	var enchanted := PackedStringArray()
	for item: Dictionary in board_words:
		if item.members.has(cell):
			enchanted.append(item.text)
	if is_tutorial and tutorial_step < 2:
		tutorial_step += 1
	words_committed.emit(word, "", enchanted)
	checkpoint_requested.emit()
	return ""

class PlacementPreview:
	var definition: TowerDefinition
	var configuration: TowerConfiguration
	var words: Array[Dictionary]
	var support: Dictionary[String, float]

func _placement_tower(raw: String, cell: Vector2i, remember := true) -> TowerInstance:
	var tower := TowerInstance.new(cell, definition_for(normalize(raw), remember), level.terrain_at(cell))
	tower.passives = _effects
	return tower

func _refresh_words() -> void:
	board_words = BoardWords.scan(occupancy, definition_for.bind(false), Vector2i(-1, -1),
		level.balance.wordplay, TowerConfiguration.board_strength(_effects))
	BoardWords.reconcile(occupancy, board_words)
	TowerConfiguration.refresh_support(towers)

func _words_after_placement(cells: Dictionary[Vector2i, TowerInstance], cell: Vector2i, remember := true) -> Array[Dictionary]:
	var words := board_words.filter(func(existing: Dictionary) -> bool:
		var anchor: Vector2i = existing["members"][0]
		var axis: Vector2i = existing["axis"]
		return Vector2(anchor - cell).cross(Vector2(axis)) != 0
	)
	words.append_array(BoardWords.scan(cells, definition_for.bind(remember), cell,
		level.balance.wordplay, TowerConfiguration.board_strength(_effects)))
	return words

func preview_base(definition: TowerDefinition) -> TowerConfiguration:
	return TowerConfiguration.resolve(definition, {}, [], LevelDefinition.Terrain.ORDINARY, _effects)

func preview_placement(word: String, cell: Vector2i) -> PlacementPreview:
	if not can_build() or not buildable(cell) or not word_error(word).is_empty():
		return null
	var hypothetical := occupancy.duplicate()
	var tower := _placement_tower(word, cell, false)
	hypothetical[cell] = tower
	var words := _words_after_placement(hypothetical, cell, false)
	var bonuses := BoardWords.bonuses_by_cell(words)
	var changed: Dictionary[Vector2i, TowerConfiguration] = {}
	for source in towers:
		var proposed: Dictionary = bonuses.get(source.cell, {})
		if proposed != source.bonuses:
			changed[source.cell] = source.configuration_for(proposed, source.upgrades)
	var preview := PlacementPreview.new()
	preview.definition = tower.definition
	preview.words = words.filter(func(item: Dictionary) -> bool: return item["members"].has(cell))
	var proposed_tower := tower.configuration_for(bonuses.get(cell, {}), tower.upgrades)
	preview.support = TowerConfiguration.incoming_support(cell, towers, changed)
	if proposed_tower.influence:
		proposed_tower.influence.contribute(0, preview.support)
	preview.configuration = proposed_tower.with_support(preview.support)
	return preview

func preview_words(word: String, cell: Vector2i) -> Array[Dictionary]:
	var preview := preview_placement(word, cell)
	return preview.words if preview != null else []

func upgrade_error(raw: String, cell: Vector2i, slot: int = -1) -> String:
	if level.balance.elemental:
		return "Upgrades unavailable."
	if not can_build():
		return "Upgrade between waves."
	var tower := tower_at(cell)
	if tower == null:
		return "Choose an existing tower."
	if slot < -1 or slot >= TowerInstance.UPGRADE_SLOTS:
		return "Choose a valid upgrade slot."
	var error := word_error(raw)
	if not error.is_empty():
		return error
	var word := normalize(raw)
	for installed: UpgradeDefinition in tower.upgrades:
		if installed != null and installed.word == word:
			return "%s is already installed on this tower." % word
	if slot == -1 and not tower.upgrades.has(null):
		return "Choose an upgrade slot to replace."
	return ""

func preview_upgrade(raw: String, cell: Vector2i, slot: int = -1) -> TowerConfiguration:
	if not upgrade_error(raw, cell, slot).is_empty():
		return null
	var tower := tower_at(cell)
	var upgrades := _proposed_upgrades(tower, normalize(raw), slot, false)
	return tower.configuration_for(tower.bonuses, upgrades).with_support(tower.support_bonuses)

func upgrade(raw: String, cell: Vector2i, slot: int = -1) -> String:
	var error := upgrade_error(raw, cell, slot)
	if not error.is_empty():
		return error
	var word := normalize(raw)
	var tower := tower_at(cell)
	tower.upgrades = _proposed_upgrades(tower, word, slot)
	tower.resolve()
	TowerConfiguration.refresh_support(towers)
	rack = remainder(rack, word)
	words_committed.emit("", word, PackedStringArray())
	checkpoint_requested.emit()
	return ""

func _proposed_upgrades(tower: TowerInstance, word: String, slot: int, remember := true) -> Array[UpgradeDefinition]:
	var upgrades := tower.upgrades.duplicate()
	var index := upgrades.find(null) if slot == -1 else slot
	upgrades[index] = corpus.upgrade_for(word, remember)
	return upgrades


func build_snapshot() -> Dictionary:
	if not can_build() or combat.wave >= level.wave_count:
		return {}
	var placed: Array[Dictionary] = []
	for tower: TowerInstance in towers:
		var slots: Array = []
		for upgrade: UpgradeDefinition in tower.upgrades:
			slots.append(null if upgrade == null else upgrade.word)
		placed.append({"cell": [tower.cell.x, tower.cell.y], "word": tower.definition.entry.word,
			"upgrades": slots, "cooldowns": tower.cooldown_snapshot()})
	var snapshot := {"mode": config.mode if config != null else "", "opening": config.opening if config != null else "",
		"level": level.snapshot(), "rack": rack, "capacity": rack_capacity,
		"constructions": constructions, "buff": buff, "perks": perks.duplicate(),
		"published": published, "coins": coins, "exchanges": exchanges, "rng": str(rng.state),
		"towers": placed, "combat": combat.build_snapshot(towers)}
	if is_tutorial:
		snapshot["tutorial_step"] = tutorial_step
	return snapshot

func dismiss_tutorial() -> void:
	if is_tutorial and can_build() and combat.wave == 1 and tutorial_step == 3:
		tutorial_step = 4
		checkpoint_requested.emit()

static func from_build_snapshot(data: Variant, shared_corpus: PlayableCorpus, legacy_save := false) -> GameSession:
	if not data is Dictionary or not shared_corpus.corpus_ready:
		return null
	var definition := LevelDefinition.from_snapshot(data.get("level"))
	if definition == null or (not definition.seed_word.is_empty() and shared_corpus.seed_word(definition.seed_word).is_empty()):
		return null
	if not Values.integer(data.get("capacity"), BASE_RACK_CAPACITY, MAX_RACK_CAPACITY) \
			or not Values.letters(data.get("rack"), int(data.capacity), definition.balance.wordplay) \
			or not Values.integer(data.get("coins"), 0, 9007199254740991) \
			or not Values.integer(data.get("exchanges"), 0, FIRST_REROLLS_PER_BUILD) \
			or not Values.int64_string(data.get("rng")):
		return null
	var placed: Variant = data.get("towers")
	if not placed is Array or placed.size() > definition.size.x * definition.size.y:
		return null
	var bought: Variant = data.get("perks", [])
	if not bought is Array or bought.size() > Passives.COSTS.size():
		return null
	var setup: CampaignConfig
	if data.get("mode", "") != "" or data.get("buff", "") != "" or (
			not data.has("mode") and definition.balance.spec == CampaignBalance.DEVELOPMENT and not definition.seed_word.is_empty()):
		setup = CampaignConfig.from_snapshot(shared_corpus, definition, data)
		if setup == null:
			return null
	var run := GameSession.new(definition, shared_corpus, false, setup)
	if run.is_tutorial:
		if definition.wave_count != Tutorial.RACKS.size() \
				or not Values.integer(data.get("tutorial_step"), 0, 4):
			return null
		run.tutorial_step = int(data.tutorial_step)
	for id: Variant in bought:
		if run.buff.is_empty() or not id is String or id not in run.perk_offers():
			return null
		run.perks.append(id)
	run._apply_passives()
	for record: Variant in placed:
		if not run._restore_tower(record):
			return null
	run._refresh_words()
	for index: int in placed.size():
		var tower := run.towers[index]
		if not tower.restore_cooldowns(placed[index].get("cooldowns"), legacy_save):
			return null
	if not run.combat.restore_build(data.get("combat"), run.towers):
		return null
	run.rack = data.rack
	run.rack_capacity = int(data.capacity)
	if definition.balance.elemental:
		if not data.get("published") is bool:
			return null
		run.published = data.published
	run.coins = int(data.coins)
	if definition.balance.fee > 0 and not data.has("constructions"):
		return null
	if not Values.integer(data.get("constructions", 0), 0, placed.size()):
		return null
	run.constructions = int(data.get("constructions", 0))
	run.exchanges = int(data.exchanges)
	run.rng.state = data.rng.to_int()
	return run

func _restore_tower(data: Variant) -> bool:
	if not data is Dictionary or not Values.cell(data.get("cell"), level.size):
		return false
	var cell := Vector2i(int(data.cell[0]), int(data.cell[1]))
	var word: Variant = data.get("word")
	var slots: Variant = data.get("upgrades")
	if not buildable(cell) or not _valid_saved_word(word) 			or not slots is Array or slots.size() != TowerInstance.UPGRADE_SLOTS:
		return false
	var tower := _placement_tower(word, cell, false)
	var installed := {}
	for index: int in slots.size():
		var upgrade: Variant = slots[index]
		if upgrade == null:
			continue
		if level.balance.elemental or not _valid_saved_word(upgrade) or installed.has(upgrade):
			return false
		tower.upgrades[index] = corpus.upgrade_for(upgrade, false)
		if tower.upgrades[index] == null:
			return false
		installed[upgrade] = true
	towers.append(tower)
	occupancy[cell] = tower
	return true

func _valid_saved_word(word: Variant) -> bool:
	return word is String and word.length() <= MAX_RACK_CAPACITY 		and normalize(word) == word \
		and (dictionary.has(word) or (elemental_rules and word in ElementRules.LEGENDS))
