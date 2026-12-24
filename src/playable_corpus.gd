class_name PlayableCorpus
extends RefCounted

const SemanticCatalog := preload("res://src/semantic_catalog.gd")
const WordRules := preload("res://src/word_rules.gd")
const RANKS_PATH := "res://data/word_ranks.json"
const MAX_INDEX_LENGTH := 16

var catalog: Dictionary[String, float] = {}
var _fixture_definitions: Dictionary[String, TowerDefinition] = {}
var _catalog_result: SemanticCatalog.LoadResult
var _standard_definitions: Dictionary[String, TowerDefinition] = {}
var corpus_ready := false
var dictionary: Dictionary = {}
var _rack_index: Dictionary[String, PackedStringArray] = {}
var _rack_signatures: Array[String] = []
var _seed_words := PackedStringArray()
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

func _init(local_definitions: Dictionary[String, TowerDefinition] = {},
		catalog_path := RANKS_PATH, dictionary_path := "res://data/dictionary.txt") -> void:
	if not local_definitions.is_empty():
		_fixture_definitions = local_definitions.duplicate()
	elif catalog_path == RANKS_PATH:
		var ranks: Variant = JSON.parse_string(FileAccess.get_file_as_string(catalog_path))
		if not ranks is Dictionary or ranks.is_empty():
			push_error("Invalid word rank index.")
			return
		for word: String in ranks:
			if not (ranks[word] is float or ranks[word] is int) or not is_finite(ranks[word]) \
					or ranks[word] < 0.0 or ranks[word] > 8.0:
				push_error("Invalid frequency for " + word)
				return
			catalog[word] = float(ranks[word])
	else:
		_catalog_result = SemanticCatalog.read_catalog(catalog_path, WordRules.normalize, WordRules.score)
		if not _catalog_result.error.is_empty():
			push_error(_catalog_result.error)
			return
		_fixture_definitions = _catalog_result.entries
	for word: String in _fixture_definitions:
		catalog[word] = _fixture_definitions[word].entry.zipf
	if local_definitions.is_empty():
		for entry: String in FileAccess.get_file_as_string(dictionary_path).split("\n", false):
			dictionary[entry] = true
		var error := _dictionary_error()
		if not error.is_empty():
			catalog.clear()
			dictionary.clear()
			push_error(error)
			return
	corpus_ready = not catalog.is_empty() \
		and (not local_definitions.is_empty() or not dictionary.is_empty())
	for word: String in catalog:
		dictionary[word] = true
	for word: String in dictionary:
		if word.length() <= LevelDefinition.STARTING_RACK_CAPACITY and WordRules.normalize(word) == word:
			_seed_words.append(word)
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

func _dictionary_error() -> String:
	for word: String in dictionary:
		if WordRules.normalize(word) != word:
			return "Dictionary contains an invalid spelling: %s" % word
		if _catalog_result != null and not is_finite(_catalog_result.generic_power_for(WordRules.score(word))):
			return "V2 fallback_power is out of range for dictionary word %s" % word
	for word: String in catalog:
		if not dictionary.has(word):
			return "Dictionary is missing catalog word %s" % word
	return ""

func definition_for(word: String, remember := true) -> TowerDefinition:
	if _fixture_definitions.has(word):
		return _fixture_definitions[word]
	if not dictionary.has(word):
		return null
	if _standard_definitions.has(word):
		return _standard_definitions[word]
	var points := WordRules.score(word)
	var definition := SemanticCatalog.standard(word, points, _catalog_result.generic_power_for(points) if _catalog_result != null else 0.0)
	if remember:
		_standard_definitions[word] = definition
	return definition

func seed_word(raw: String) -> String:
	var word := WordRules.normalize(raw)
	return word if corpus_ready and word.length() <= LevelDefinition.STARTING_RACK_CAPACITY and dictionary.has(word) else ""

func random_seed_word(length: int) -> String:
	return _tiers[length].pick_random() if _tiers.has(length) else ""

func upgrade_for(word: String, remember := true) -> UpgradeDefinition:
	var definition := definition_for(word, remember)
	return definition.upgrade if definition != null else null
