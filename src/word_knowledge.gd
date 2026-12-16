class_name WordKnowledge
extends RefCounted

const BoardWords := preload("res://src/board_words.gd")

enum Role { TOWER, UPGRADE, BOARD }
const ROLE_KEYS := ["tower", "upgrade", "board"]

var _profile: PlayerProfile

func _init(profile: PlayerProfile) -> void:
	_profile = profile

func mastered(word: String) -> bool:
	if word.length() < 3 or word in GameSession.ElementRules.LEGENDS:
		return false
	return _profile.placements.get(GameSession.ElementRules.delivery_for(word), 0) >= 50

func knows(word: String, role: Role) -> bool:
	return _profile.discoveries.get(word, {}).has(ROLE_KEYS[role])

func has_unknown_enchantment(words: Array[Dictionary]) -> bool:
	for word: Dictionary in words:
		if not knows(word["text"], Role.BOARD):
			return true
	return false

func placement_configuration(word: String, configuration: TowerConfiguration,
		formed_words: Array[Dictionary]) -> TowerConfiguration:
	# Formed words can change both the new tower and its prospective support sources.
	if knows(word, Role.TOWER) and not has_unknown_enchantment(formed_words):
		return configuration
	return null

func board_word_caption(word: Dictionary) -> String:
	return BoardWords.describe(word, knows(word["text"], Role.BOARD))

func lexical_definitions(entry: LexicalEntry) -> Array[String]:
	# The production catalog can retain just the classifier's chosen sense.
	if entry.senses.size() == 1 and not (knows(entry.word, Role.TOWER) or knows(entry.word, Role.UPGRADE)):
		return []
	var definitions := entry.senses.duplicate()
	definitions.sort()
	return definitions
