class_name PlayableCorpus
extends RefCounted

const WordRules := preload("res://src/word_rules.gd")
const Values := preload("res://src/snapshot_values.gd")
const RANKS_PATH := "res://data/word_ranks.json"
const MAX_INDEX_LENGTH := 16

var catalog: Dictionary[String, float] = {}
var corpus_ready := false
var dictionary: Dictionary = {}
var _rack_index: Dictionary[String, PackedStringArray] = {}
var _rack_signatures: Array[String] = []
var _tiers := {}
var _common := PackedStringArray()

func common_words() -> PackedStringArray:
	if _common.is_empty():
		var by_frequency := {}
		for word: String in catalog:
			var frequency := catalog[word]
			if not by_frequency.has(frequency):
				by_frequency[frequency] = []
			by_frequency[frequency].append(word)
		var ranks := by_frequency.keys()
		ranks.sort()
		ranks.reverse()
		for rank: float in ranks:
			by_frequency[rank].sort()
			for word: String in by_frequency[rank]:
				_common.append(word)
				if _common.size() == 1000:
					return _common
	return _common

func _init(local_ranks: Dictionary[String, float] = {}) -> void:
	if not local_ranks.is_empty():
		catalog = local_ranks.duplicate()
	else:
		var ranks: Variant = JSON.parse_string(FileAccess.get_file_as_string(RANKS_PATH))
		if not ranks is Dictionary or ranks.is_empty():
			push_error("Invalid word rank index.")
			return
		var source := FileAccess.get_file_as_string("res://data/dictionary.txt")
		if source.is_empty():
			push_error("Missing playable dictionary.")
			return
		for word: String in source.split("\n", false):
			if WordRules.normalize(word) != word:
				push_error("Dictionary contains an invalid spelling: " + word)
				return
			dictionary[word] = true
		for word: String in ranks:
			if not dictionary.has(word) or not Values.number(ranks[word], 0.0, 8.0):
				push_error("Invalid rank entry: " + word)
				return
			catalog[word] = float(ranks[word])
	corpus_ready = true
	for word: String in catalog:
		dictionary[word] = true
	for word: String in dictionary:
		if word.length() <= LevelDefinition.STARTING_RACK_CAPACITY and WordRules.normalize(word) == word:
			if not _tiers.has(word.length()):
				_tiers[word.length()] = []
			_tiers[word.length()].append(word)
		if word.length() <= MAX_INDEX_LENGTH:
			var letters := word.split("")
			letters.sort()
			var signature := "".join(letters)
			if not _rack_index.has(signature):
				_rack_index[signature] = PackedStringArray()
			_rack_index[signature].append(word)
	_rack_signatures.assign(_rack_index.keys())
	_rack_signatures.sort()
	catalog.make_read_only()
	dictionary.make_read_only()
	_rack_index.make_read_only()
	_rack_signatures.make_read_only()

func seed_word(raw: String) -> String:
	var word := WordRules.normalize(raw)
	return word if corpus_ready and word.length() <= LevelDefinition.STARTING_RACK_CAPACITY and dictionary.has(word) else ""

func random_seed_word(length: int) -> String:
	return _tiers[length].pick_random() if _tiers.has(length) else ""
