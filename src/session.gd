class_name GameSession
extends RefCounted

const BoardWords := preload("res://src/board_words.gd")
const CombatRuntime := preload("res://src/combat.gd")
const WIDTH := 14
const HEIGHT := 12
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
const FIXTURE := ["FIRE", "STONE", "FIST", "RAT", "RAFT", "AIM", "TEA", "EAT", "OAR", "ART", "TRAMPOLINE", "POISON", "FART", "ICE", "STORM", "ARROW"]

var catalog: Dictionary = {}
var corpus_ready := false
var dictionary: Dictionary = {}
var _rack_index: Dictionary = {}
var rack := ""
var towers: Array[Dictionary] = []
var occupancy: Dictionary = {}
var board_words: Array[Dictionary] = []
var routes: Array[PackedVector2Array] = []
var road: Dictionary = {}
var exchanges := 1
var combat := CombatRuntime.new()
var rng := RandomNumberGenerator.new()

func _init(seed_value: int = 42, fixture: bool = false) -> void:
	rng.seed = seed_value
	_add_route(UPPER_PATH)
	_add_route(LOWER_PATH)
	combat.setup(routes, seed_value)
	if fixture:
		for word: String in FIXTURE:
			catalog[word] = {"word": word, "score": score(word), "definitions": [], "effects": ["physical"], "delivery": "projectile", "modifier": ""}
	else:
		catalog = _load_catalog()
	if not fixture:
		var source := FileAccess.get_file_as_string("res://data/dictionary.txt")
		for entry: String in source.split("\n", false):
			dictionary[entry] = true
	corpus_ready = not catalog.is_empty() and (fixture or not dictionary.is_empty())
	for word: String in catalog:
		dictionary[word] = true
	for word: String in dictionary:
		if word.length() <= 10:
			var letters := word.split("")
			letters.sort()
			var signature := "".join(letters)
			if not _rack_index.has(signature):
				_rack_index[signature] = PackedStringArray()
			_rack_index[signature].append(word)
	if corpus_ready:
		rack = "FIRESTONE"
		refill()

static func _load_catalog() -> Dictionary:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/words.json"))
	if not parsed is Dictionary or parsed.get("version") != 1 or not parsed.get("words") is Array:
		return {}
	var entries: Dictionary = {}
	for value: Variant in parsed["words"]:
		if not value is Dictionary:
			return {}
		var word: Variant = value.get("word")
		if not word is String or word.is_empty() or word != normalize(word) or entries.has(word):
			return {}
		if value.get("score") != score(word) or not value.get("definitions") is Array or value["definitions"].is_empty():
			return {}
		if not value.get("effects") is Array or not value.get("delivery") is String or not value.get("modifier") is String:
			return {}
		var selected_sense := int(value.get("selected_sense", 0))
		if selected_sense < 0 or selected_sense >= value["definitions"].size():
			return {}
		if not CombatRuntime.compatible(value["effects"], value["delivery"], value["modifier"]):
			return {}
		entries[word] = value
	return entries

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
	if rack_words().is_empty():
		var candidates: PackedStringArray = []
		for word: String in catalog:
			if word.length() == 3:
				candidates.append(word)
		candidates.sort()
		if candidates.is_empty():
			return
		var guaranteed := candidates[rng.randi_range(0, candidates.size() - 1)]
		rack = rack.left(10 - guaranteed.length()) + guaranteed
	while rack.length() < 10:
		if rack.length() % 3 == 0:
			rack += "AEIOU"[rng.randi_range(0, 4)]
		else:
			rack += BAG[rng.randi_range(0, BAG.length() - 1)]

func _offer_specialist() -> void:
	var options: PackedStringArray = []
	for word: String in catalog:
		if word.length() > 7:
			continue
		var definition: Dictionary = catalog[word]
		if definition["effects"] == ["physical"] and definition["delivery"] == "projectile" and definition["modifier"] == "":
			continue
		var available := rack
		var missing := ""
		for letter: String in word:
			var index := available.find(letter)
			if index < 0:
				missing += letter
			else:
				available = available.erase(index, 1)
		if missing.length() <= 10 - rack.length():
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
	if combat.active:
		return false
	combat.attacks.clear()
	if combat.outcome.is_empty():
		refill(combat.wave % 2 == 0)
		exchanges = 1
	return true

func exchange() -> bool:
	if not can_build() or exchanges == 0:
		return false
	exchanges -= 1
	rack = ""
	refill(true)
	return true

func definition_for(word: String) -> Dictionary:
	if catalog.has(word):
		return catalog[word]
	if dictionary.has(word):
		return {"word": word, "score": score(word), "definitions": [], "effects": ["physical"],
			"delivery": "projectile", "modifier": "", "standard": true}
	return {}

func rack_words() -> PackedStringArray:
	var letters := rack.split("")
	letters.sort()
	var signatures: Dictionary = {"": true}
	for letter: String in letters:
		for prefix: String in signatures.keys():
			signatures[prefix + letter] = true
	var matches := PackedStringArray()
	for signature: String in signatures:
		if _rack_index.has(signature):
			matches.append_array(_rack_index[signature])
	return matches

func hints() -> Array[String]:
	var options: Array[String] = []
	options.assign(rack_words())
	options.sort_custom(func(a: String, b: String) -> bool:
		var rank_a := float(catalog.get(a, {}).get("zipf", 0))
		var rank_b := float(catalog.get(b, {}).get("zipf", 0))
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
	var tower := {"cell": cell, "definition": definition_for(word), "bonuses": {}, "cooldown": 0.0}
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
	return ""

func preview_words(word: String, cell: Vector2i) -> Array[Dictionary]:
	if not can_build() or not buildable(cell) or not word_error(word).is_empty():
		return []
	var hypothetical := occupancy.duplicate()
	hypothetical[cell] = {"definition": definition_for(normalize(word))}
	return BoardWords.scan(hypothetical, definition_for, cell).filter(func(item: Dictionary) -> bool:
		return item["members"].has(cell)
	)
