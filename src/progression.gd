class_name Progression
extends RefCounted

const REQUIREMENTS := {
	"Shorthand": ["Level", 1],
	"Workshop": ["Level", 2],
	"Crosswords": ["Discoveries", 12],
	"Patron": ["Mastered", 3],
	"Epic": ["Level", 4],
	"Ballistics": ["Discoveries", 50],
}

var mastered: Array[String] = []
var unlocked: Array[String] = []
var level := 1
var limit: int:
	get: return level + 2
var _counts: Dictionary

func _init(profile: PlayerProfile, corpus: PlayableCorpus, before_attempt := "") -> void:
	var wins := {}
	for result: Dictionary in profile.campaigns.values():
		var word: String = result.seed
		if result.result == "won" and result.get("daily", {}).is_empty() and word.length() == result.length \
				and not word.is_empty() and corpus.seed_word(word) == word:
			wins[word] = true
			level = maxi(level, mini(8, word.length() - 1))
	mastered.assign(wins.keys())
	mastered.sort()
	var discoveries := profile.discoveries.size()
	if not before_attempt.is_empty():
		for roles: Dictionary in profile.discoveries.values():
			if roles.values().all(func(role: Dictionary) -> bool: return role.attempt == before_attempt):
				discoveries -= 1
	_counts = {"Level": level, "Mastered": mastered.size(), "Discoveries": discoveries}
	for id: String in REQUIREMENTS:
		var rule: Array = REQUIREMENTS[id]
		if _counts[rule[0]] >= rule[1]:
			unlocked.append(id)

func requirement(id: String) -> String:
	var rule: Array = REQUIREMENTS[id]
	return "%s %d / %d" % [rule[0], mini(_counts[rule[0]], rule[1]), rule[1]]

func openings(word: String) -> Array[String]:
	var options: Array[String] = []
	for win in mastered:
		if win.length() == word.length():
			options.append(win)
	if options.is_empty():
		options.append(word)
	return options

class Changes:
	var mastered: Array[String] = []
	var passives: Array[String] = []
	var previous_level: int
	var level: int
	var limit: int

func changes(after: Progression) -> Changes:
	var rewards := Changes.new()
	rewards.previous_level = level
	rewards.level = after.level
	rewards.limit = after.limit
	for word in after.mastered:
		if word not in mastered:
			rewards.mastered.append(word)
	for id in after.unlocked:
		if id not in unlocked:
			rewards.passives.append(id)
	return rewards
