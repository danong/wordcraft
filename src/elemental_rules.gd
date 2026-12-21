extends RefCounted

const WordRules := preload("res://src/word_rules.gd")
const SPELLING := {
	"aura": "Matching first and last letters",
	"blast": "Repeated letter after checking Aura",
	"beam": "Five or more distinct letters without repeats",
	"projectile": "Three or four distinct letters without repeats",
}
const PIGMENTS := {
	"wind": "knockback", "nature": "poison", "earth": "sunder", "ice": "chill",
	"fire": "burn", "water": "wet", "lightning": "lightning", "physical": "physical",
}
const CLASSES := {
	"fire/wind": "Firestorm",
	"lightning/water": "Tempest",
	"ice/wind": "Blizzard",
	"earth/fire": "Volcano",
	"nature/water": "Swamp",
	"earth/ice": "Avalanche",
}
const LEGENDS := ["YEET", "PHOENIX", "MIDAS", "NULL", "EUREKA"]


class Identity:
	var word: String
	var element := "physical"
	var affinity := 0
	var score: int
	var delivery: String


class Resolution:
	var element: String
	var affinity := 0
	var power: float
	var delivery: String
	var special := ""



static var entries: Dictionary
static var definitions: Dictionary
static var reasons: Dictionary

var influence := false


func _init() -> void:
	if not definitions.is_empty():
		return
	var catalog: Dictionary = JSON.parse_string(
		FileAccess.get_file_as_string("res://data/elements.json")
	)
	assert(catalog.version == 3)
	entries = catalog.entries
	definitions = catalog.definitions
	reasons = catalog.reasons


static func affinity_label(element: String, strength: int) -> String:
	return element.capitalize() if strength == 0 else "%s %d" % [element.capitalize(), strength]


static func delivery_for(word: String) -> String:
	if word[0] == word[-1]:
		return "aura"
	for i in word.length():
		if word.find(word[i]) < i:
			return "blast"
	return "beam" if word.length() >= 5 else "projectile"


func identity(word: String) -> Identity:
	var result := Identity.new()
	result.word = word
	result.score = WordRules.score(word)
	result.delivery = delivery_for(word)
	if word in ["YEET", "MIDAS", "PHOENIX"]:
		result.element = {"YEET": "wind", "MIDAS": "earth", "PHOENIX": "fire"}[word]
		result.affinity = 3
	elif entries.has(word):
		result.element = entries[word][0]
		result.affinity = int(entries[word][1])
	return result


static func resolve(
	base: Identity, horizontal: Identity = null, vertical: Identity = null
) -> Resolution:
	var result := Resolution.new()
	result.delivery = base.delivery
	result.power = base.score
	result.affinity = base.affinity
	var winner := base
	for source: Identity in [horizontal, vertical]:
		if source == null:
			continue
		result.power += source.score * 0.25
		result.affinity += source.affinity
		if (
			source.affinity > winner.affinity
			or (
				winner != base
				and source.affinity == winner.affinity
				and source.score > winner.score
			)
		):
			winner = source
	result.element = winner.element
	if base.word in LEGENDS:
		result.special = base.word
	elif horizontal and vertical and horizontal.affinity == 3 and vertical.affinity == 3:
		var pair := [horizontal.element, vertical.element]
		pair.sort()
		result.special = CLASSES.get("/".join(pair), "")
	return result


static func attack(result: Resolution) -> GameplayBehavior:
	var behavior := GameplayBehavior.new()
	behavior.targeting = GameplayBehavior.Targeting.NEAREST_ENEMY
	behavior.delivery = "pulse" if result.delivery == "blast" else result.delivery
	behavior.effects = ["physical"]
	behavior.element = result.element
	behavior.affinity = result.affinity
	behavior.special = result.special
	return behavior
