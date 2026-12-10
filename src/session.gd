class_name GameSession
extends RefCounted

const BoardWords := preload("res://src/board_words.gd")
const SemanticCatalog := preload("res://src/semantic_catalog.gd")
const CombatRuntime := preload("res://src/combat.gd")
const BehaviorRuntime := preload("res://src/behavior_execution.gd")
const WIDTH := 14
const HEIGHT := 12
const BASE_RACK_CAPACITY := 10
const MAX_RACK_CAPACITY := 16
const FREE_REROLLS_PER_BUILD := 1
const REROLL_COIN_COST := 5
const EXPANSION_COIN_COST := 12
const POINTS := {
	"A": 1, "B": 3, "C": 3, "D": 2, "E": 1, "F": 4, "G": 2, "H": 4, "I": 1,
	"J": 8, "K": 5, "L": 1, "M": 3, "N": 1, "O": 1, "P": 3, "Q": 10, "R": 1,
	"S": 1, "T": 1, "U": 1, "V": 4, "W": 4, "X": 8, "Y": 4, "Z": 10,
}
const UPPER_PATH: Array[Vector2i] = [
	Vector2i(0, 2), Vector2i(5, 2), Vector2i(5, 5),
	Vector2i(9, 5), Vector2i(9, 6), Vector2i(13, 6),
]
const LOWER_PATH: Array[Vector2i] = [
	Vector2i(0, 9), Vector2i(3, 9), Vector2i(3, 7), Vector2i(7, 7),
	Vector2i(7, 10), Vector2i(11, 10), Vector2i(11, 6), Vector2i(13, 6),
]
const BAG := "AAAAAAAAABBCCDDDDEEEEEEEEEEEEFFGGGHHIIIIIIIIIJKLLLLMMNNNNNNOOOOOOOOPPQRRRRRRSSSSTTTTTTUUUUVVWWXYYZ"

var catalog: Dictionary[String, TowerDefinition] = {}
var _catalog_result: SemanticCatalog.LoadResult
var _standard_definitions: Dictionary[String, TowerDefinition] = {}
var corpus_ready := false
var dictionary: Dictionary = {}
var _rack_index: Dictionary[String, PackedStringArray] = {}
var _rack_signatures: Array[String] = []
var _rescue_words := PackedStringArray()
var _specialists := PackedStringArray()
var rack := ""
var rack_capacity := BASE_RACK_CAPACITY
var coins := 0
var _coins_collected := 0
var towers: Array[TowerInstance] = []
var occupancy: Dictionary[Vector2i, TowerInstance] = {}
var board_words: Array[Dictionary] = []
var routes: Array[PackedVector2Array] = []
var road: Dictionary = {}
var exchanges := FREE_REROLLS_PER_BUILD
var combat := CombatRuntime.new()
var rng := RandomNumberGenerator.new()

func _init(seed_value: int = 42, local_words := PackedStringArray(),
		catalog_path := "res://data/words.json", dictionary_path := "res://data/dictionary.txt",
		corpus_source: GameSession = null) -> void:
	rng.seed = seed_value
	_add_route(UPPER_PATH)
	_add_route(LOWER_PATH)
	combat.setup(routes, seed_value)
	if corpus_source != null and corpus_source.corpus_ready:
		_catalog_result = corpus_source._catalog_result
		catalog = corpus_source.catalog
		dictionary = corpus_source.dictionary
		_rack_index = corpus_source._rack_index
		_rack_signatures = corpus_source._rack_signatures
		_rescue_words = corpus_source._rescue_words
		_specialists = corpus_source._specialists
		corpus_ready = true
	else:
		_load_corpus(local_words, catalog_path, dictionary_path)
	if corpus_ready:
		rack = "FIRESTONE".left(rack_capacity)
		refill()

func restart() -> GameSession:
	return GameSession.new(rng.seed, PackedStringArray(), "", "", self) if corpus_ready else GameSession.new()

func _load_corpus(local_words: PackedStringArray, catalog_path: String, dictionary_path: String) -> void:
	if not local_words.is_empty():
		for word: String in local_words:
			catalog[word] = SemanticCatalog.standard(word, score(word), false)
	else:
		_catalog_result = SemanticCatalog.read_catalog(catalog_path, normalize, score)
		if not _catalog_result.error.is_empty():
			push_error(_catalog_result.error)
			return
		catalog = _catalog_result.entries
		var source := FileAccess.get_file_as_string(dictionary_path)
		for entry: String in source.split("\n", false):
			dictionary[entry] = true
		if _catalog_result.version == 2:
			var error := _v2_dictionary_error()
			if not error.is_empty():
				catalog.clear()
				dictionary.clear()
				push_error(error)
				return
	corpus_ready = not catalog.is_empty() and (not local_words.is_empty() or not dictionary.is_empty())
	for word: String in catalog:
		dictionary[word] = true
	for word: String in dictionary:
		if word.length() == 3 and (_uses_v2() or catalog.has(word)):
			_rescue_words.append(word)
		if word.length() <= MAX_RACK_CAPACITY:
			var letters := word.split("")
			letters.sort()
			var signature := "".join(letters)
			if not _rack_index.has(signature):
				_rack_index[signature] = PackedStringArray()
			_rack_index[signature].append(word)
	_rack_signatures.assign(_rack_index.keys())
	_rack_signatures.sort()
	_rescue_words.sort()
	for word: String in catalog:
		if word.length() <= 7 and _offers_specialist(catalog[word]):
			_specialists.append(word)

func _uses_v2() -> bool:
	return _catalog_result != null and _catalog_result.version == 2

func _offers_specialist(definition: TowerDefinition) -> bool:
	if definition.behaviors.size() != 1:
		return true
	var behavior := definition.behaviors[0]
	if behavior.effects != ["physical"] or behavior.delivery != "projectile" or not behavior.modifier.is_empty():
		return true
	return _uses_v2() and not definition.entry.standard and TowerConfiguration.has_projectile_specialization(
		definition.entry.score, behavior)

func _v2_dictionary_error() -> String:
	for word: String in dictionary:
		if normalize(word) != word:
			return "V2 dictionary contains an invalid spelling: %s" % word
		if not is_finite(_catalog_result.generic_power_for(score(word))):
			return "V2 fallback_power is out of range for dictionary word %s" % word
	for word: String in catalog:
		if not dictionary.has(word):
			return "V2 dictionary is missing catalog word %s" % word
	return ""

func _add_route(corners: Array[Vector2i]) -> void:
	var points := PackedVector2Array()
	var cell: Vector2i = corners[0]
	points.append(Vector2(cell))
	road[cell] = true
	for index: int in range(1, corners.size()):
		var destination: Vector2i = corners[index]
		while cell != destination:
			cell += (destination - cell).sign()
			points.append(Vector2(cell))
			road[cell] = true
	routes.append(points)

static func normalize(raw: String) -> String:
	var word := raw.strip_edges()
	if word.length() < 3:
		return ""
	for index: int in word.length():
		var code := word.unicode_at(index)
		if not ((code >= 65 and code <= 90) or (code >= 97 and code <= 122)):
			return ""
	return word.to_upper()

static func score(raw: String) -> int:
	var total := 0
	for letter: String in normalize(raw):
		total += int(POINTS[letter])
	return total

static func remainder(letters: String, word: String) -> String:
	for letter: String in word:
		var index := letters.find(letter)
		if index < 0:
			return "!"
		letters = letters.erase(index, 1)
	return letters

func refill(offer_specialist := false) -> void:
	if offer_specialist:
		_offer_specialist()
	if rack_words().is_empty() and not _rescue_words.is_empty():
		var guaranteed := _rescue_words[rng.randi_range(0, _rescue_words.size() - 1)]
		rack = rack.left(rack_capacity - guaranteed.length()) + guaranteed
	while rack.length() < rack_capacity:
		_draw_letter()

func _draw_letter() -> void:
	var pool := "AEIOU" if rack.length() % 3 == 0 else BAG
	rack += pool[rng.randi_range(0, pool.length() - 1)]

func _offer_specialist() -> void:
	var vacancies := rack_capacity - rack.length()
	if vacancies <= 0 and _uses_v2():
		return
	var options: PackedStringArray = []
	for word: String in _specialists:
		var available := rack
		var missing := ""
		for letter: String in word:
			var index := available.find(letter)
			if index < 0:
				missing += letter
				if missing.length() > vacancies:
					break
			else:
				available = available.erase(index, 1)
		if missing.length() <= vacancies:
			options.append(missing)
	if not options.is_empty():
		rack += options[rng.randi_range(0, options.size() - 1)]

func can_build() -> bool:
	return corpus_ready and not combat.active and combat.outcome.is_empty()

func start_wave() -> bool:
	if not can_build():
		return false
	combat.start_wave()
	return combat.active

func step() -> bool:
	if not combat.active:
		return false
	combat.step(1.0 / 60.0, towers)
	coins += combat.coins_earned - _coins_collected
	_coins_collected = combat.coins_earned
	if combat.active:
		return false
	combat.attacks.clear()
	if combat.outcome.is_empty():
		refill(combat.wave % 2 == 0)
		exchanges = FREE_REROLLS_PER_BUILD
	return true

func reroll_cost() -> int:
	return 0 if exchanges > 0 else REROLL_COIN_COST

func can_reroll() -> bool:
	return can_build() and coins >= reroll_cost()

func exchange() -> bool:
	if not can_reroll():
		return false
	coins -= reroll_cost()
	if exchanges > 0:
		exchanges -= 1
	rack = ""
	refill(true)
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
	return true

func definition_for(word: String) -> TowerDefinition:
	if catalog.has(word):
		return catalog[word]
	if not dictionary.has(word):
		return null
	if not _standard_definitions.has(word):
		var points := score(word)
		if _uses_v2():
			_standard_definitions[word] = SemanticCatalog.standard_v2(word, points, _catalog_result.generic_power_for(points))
		else:
			_standard_definitions[word] = SemanticCatalog.standard(word, points)
	return _standard_definitions[word]

func tower_at(cell: Vector2i) -> TowerInstance:
	return occupancy.get(cell)

func rack_words() -> PackedStringArray:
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
		var first := _rack_signatures.bsearch(signature)
		if first == _rack_signatures.size() or not _rack_signatures[first].begins_with(signature):
			continue
		if _rack_signatures[first] == signature:
			matches.append_array(_rack_index[signature])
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
	if not dictionary.has(word):
		return "Not in the wordcraft dictionary."
	if remainder(rack, word) == "!":
		return "The rack lacks the required letters."
	return ""

func buildable(cell: Vector2i) -> bool:
	return Rect2i(0, 0, WIDTH, HEIGHT).has_point(cell) and not road.has(cell) and not occupancy.has(cell)

func place(raw: String, cell: Vector2i) -> String:
	if not can_build():
		return "Build between waves."
	var error := word_error(raw)
	if not error.is_empty():
		return error
	if not buildable(cell):
		return "Choose an empty cell off the paths."
	var word := normalize(raw)
	var tower := TowerInstance.new(cell, definition_for(word))
	rack = remainder(rack, word)
	occupancy[cell] = tower
	towers.append(tower)
	board_words = board_words.filter(func(existing: Dictionary) -> bool:
		var anchor: Vector2i = existing["members"][0]
		var axis: Vector2i = existing["axis"]
		return Vector2(anchor - cell).cross(Vector2(axis)) != 0
	)
	board_words.append_array(BoardWords.scan(occupancy, definition_for, cell))
	BoardWords.reconcile(occupancy, board_words)
	BehaviorRuntime.refresh_support(towers)
	return ""

func preview_words(word: String, cell: Vector2i) -> Array[Dictionary]:
	if not can_build() or not buildable(cell) or not word_error(word).is_empty():
		return []
	var hypothetical := occupancy.duplicate()
	hypothetical[cell] = TowerInstance.new(cell, definition_for(normalize(word)))
	return BoardWords.scan(hypothetical, definition_for, cell).filter(func(item: Dictionary) -> bool:
		return item["members"].has(cell)
	)

func upgrade_error(raw: String, cell: Vector2i, slot: int = -1) -> String:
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
	var upgrades := _proposed_upgrades(tower, normalize(raw), slot)
	return TowerConfiguration.resolve(tower.definition, tower.bonuses, upgrades).with_support(tower.support_bonuses)

func upgrade(raw: String, cell: Vector2i, slot: int = -1) -> String:
	var error := upgrade_error(raw, cell, slot)
	if not error.is_empty():
		return error
	var word := normalize(raw)
	var tower := tower_at(cell)
	tower.upgrades = _proposed_upgrades(tower, word, slot)
	tower.resolve()
	BehaviorRuntime.refresh_support(towers)
	rack = remainder(rack, word)
	return ""

func _proposed_upgrades(tower: TowerInstance, word: String, slot: int) -> Array[UpgradeDefinition]:
	var upgrades := tower.upgrades.duplicate()
	var index := upgrades.find(null) if slot == -1 else slot
	if _uses_v2():
		upgrades[index] = definition_for(word).upgrade
	else:
		upgrades[index] = UpgradeDefinition.for_word(word, score(word))
	return upgrades
