class_name PlayableCorpus
extends RefCounted

const SemanticCatalog := preload("res://src/semantic_catalog.gd")
const WordRules := preload("res://src/word_rules.gd")
const MAX_INDEX_LENGTH := 16

var catalog: Dictionary[String, TowerDefinition] = {}
var _catalog_result: SemanticCatalog.LoadResult
var _standard_definitions: Dictionary[String, TowerDefinition] = {}
var corpus_ready := false
var dictionary: Dictionary = {}
var _rack_index: Dictionary[String, PackedStringArray] = {}
var _rack_signatures: Array[String] = []
var _rescue_words := PackedStringArray()
var _specialists := PackedStringArray()
var _seed_words := PackedStringArray()
var _tiers := {}
var _common := PackedStringArray()

func common_words() -> PackedStringArray:
	if _common.is_empty():
		var by_frequency := {}
		for word: String in catalog:
			var frequency := catalog[word].entry.zipf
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

func _init(local_definitions: Dictionary[String, TowerDefinition] = {}, catalog_path := "res://data/words.json", dictionary_path := "res://data/dictionary.txt") -> void:
	if not local_definitions.is_empty():
		catalog = local_definitions.duplicate()
	else:
		_catalog_result = SemanticCatalog.read_catalog(catalog_path, WordRules.normalize, WordRules.score)
		if not _catalog_result.error.is_empty():
			push_error(_catalog_result.error)
			return
		catalog = _catalog_result.entries
		var source := FileAccess.get_file_as_string(dictionary_path)
		for entry: String in source.split("\n", false):
			dictionary[entry] = true
		var error := _dictionary_error()
		if not error.is_empty():
			catalog.clear()
			dictionary.clear()
			push_error(error)
			return
	corpus_ready = not catalog.is_empty() and (not local_definitions.is_empty() or not dictionary.is_empty())
	for word: String in catalog:
		dictionary[word] = true
	for word: String in dictionary:
		if word.length() <= LevelDefinition.STARTING_RACK_CAPACITY and WordRules.normalize(word) == word:
			_seed_words.append(word)
			if not _tiers.has(word.length()):
				_tiers[word.length()] = []
			_tiers[word.length()].append(word)
		if word.length() == 3:
			_rescue_words.append(word)
		if word.length() <= MAX_INDEX_LENGTH:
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

	catalog.make_read_only()
	dictionary.make_read_only()
	_rack_index.make_read_only()
	_rack_signatures.make_read_only()

func _offers_specialist(definition: TowerDefinition) -> bool:
	if definition.behaviors.size() != 1:
		return true
	var behavior := definition.behaviors[0]
	if behavior.effects != ["physical"] or behavior.delivery != "projectile" or behavior.piercing:
		return true
	return not definition.entry.standard and TowerConfiguration.has_projectile_specialization(
		definition.entry.score, behavior)

func _dictionary_error() -> String:
	for word: String in dictionary:
		if WordRules.normalize(word) != word:
			return "V2 dictionary contains an invalid spelling: %s" % word
		if not is_finite(_catalog_result.generic_power_for(WordRules.score(word))):
			return "V2 fallback_power is out of range for dictionary word %s" % word
	for word: String in catalog:
		if not dictionary.has(word):
			return "V2 dictionary is missing catalog word %s" % word
	return ""

func definition_for(word: String, remember := true) -> TowerDefinition:
	if catalog.has(word):
		return catalog[word]
	if not dictionary.has(word):
		return null
	if _standard_definitions.has(word):
		return _standard_definitions[word]
	var points := WordRules.score(word)
	var definition := SemanticCatalog.standard(word, points, _catalog_result.generic_power_for(points))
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
