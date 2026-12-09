class_name GameSession
extends RefCounted

const BoardWords := preload("res://src/board_words.gd")
const CombatRuntime := preload("res://src/combat.gd")
const WIDTH := 14
const HEIGHT := 12
const POINTS := "1332142418513113A11114484A"
const BAG := "AAAAAAAAABBCCDDDDEEEEEEEEEEEEFFGGGHHIIIIIIIIIJKLLLLMMNNNNNNOOOOOOOOPPQRRRRRRSSSSTTTTTTUUUUVVWWXYYZ"
const FIXTURE := ["FIRE", "STONE", "FIST", "RAT", "RAFT", "AIM", "TEA", "EAT", "OAR", "ART", "TRAMPOLINE", "POISON", "FART", "ICE", "STORM", "ARROW"]

var catalog: Dictionary = {}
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
	var upper := [Vector2i(0, 2), Vector2i(5, 2), Vector2i(5, 5), Vector2i(9, 5), Vector2i(9, 6), Vector2i(13, 6)]
	var lower := [Vector2i(0, 9), Vector2i(3, 9), Vector2i(3, 7), Vector2i(7, 7), Vector2i(7, 10), Vector2i(11, 10), Vector2i(11, 6), Vector2i(13, 6)]
	_add_route(upper)
	_add_route(lower)
	combat.setup(routes, seed_value)
	if not fixture and FileAccess.file_exists("res://data/words.json"):
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/words.json"))
		if parsed is Dictionary and parsed.get("version") == 1:
			for item: Dictionary in parsed["words"]:
				catalog[item["word"]] = item
	if catalog.is_empty():
		for word: String in FIXTURE:
			catalog[word] = {"word": word, "score": score(word), "definitions": [], "effects": ["physical"], "delivery": "projectile", "modifier": ""}
	rack = "FIRESTONE"
	refill()

func _add_route(corners: Array) -> void:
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
		total += POINTS.substr(letter.unicode_at(0) - 65, 1).hex_to_int()
	return total

static func remainder(letters: String, word: String) -> String:
	for letter: String in word:
		var index := letters.find(letter)
		if index < 0:
			return "!"
		letters = letters.erase(index, 1)
	return letters

func refill() -> void:
	var playable := false
	for word: String in catalog:
		if remainder(rack, word) != "!":
			playable = true
			break
	if not playable:
		var candidates: PackedStringArray = []
		for word: String in catalog:
			if word.length() == 3:
				candidates.append(word)
		candidates.sort()
		var guaranteed := candidates[rng.randi_range(0, candidates.size() - 1)]
		rack = rack.left(10 - guaranteed.length()) + guaranteed
	while rack.length() < 10:
		if rack.length() % 3 == 0:
			rack += "AEIOU"[rng.randi_range(0, 4)]
		else:
			rack += BAG[rng.randi_range(0, BAG.length() - 1)]

func can_build() -> bool:
	return not combat.active and combat.outcome.is_empty()

func step() -> bool:
	if not combat.active:
		return false
	combat.step(1.0 / 60.0, towers)
	if combat.active:
		return false
	if combat.outcome.is_empty():
		refill()
		exchanges = 1
	return true

func exchange() -> bool:
	if not can_build() or exchanges == 0:
		return false
	exchanges -= 1
	rack = ""
	refill()
	return true

func word_error(raw: String) -> String:
	var word := normalize(raw)
	if not catalog.has(word):
		return "Word unavailable. Use an English word with at least 3 letters."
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
	var tower := {"cell": cell, "definition": catalog[word], "bonuses": {}, "cooldown": 0.0}
	rack = remainder(rack, word)
	occupancy[cell] = tower
	towers.append(tower)
	board_words = board_words.filter(func(existing: Dictionary) -> bool:
		var anchor: Vector2i = existing["members"][0]
		var axis: Vector2i = existing["axis"]
		return Vector2(anchor - cell).cross(Vector2(axis)) != 0
	)
	board_words.append_array(BoardWords.scan(occupancy, catalog, cell))
	BoardWords.reconcile(occupancy, board_words)
	return ""

func preview_words(word: String, cell: Vector2i) -> Array[Dictionary]:
	if not can_build() or not buildable(cell) or not word_error(word).is_empty():
		return []
	var hypothetical := occupancy.duplicate()
	hypothetical[cell] = {"definition": catalog[normalize(word)]}
	return BoardWords.scan(hypothetical, catalog, cell).filter(func(item: Dictionary) -> bool:
		return item["members"].has(cell)
	)
