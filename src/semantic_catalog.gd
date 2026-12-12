extends RefCounted

const V2 := preload("res://src/semantic_catalog_v2.gd")

class LoadResult:
	var entries: Dictionary[String, TowerDefinition] = {}
	var generic_power := PackedFloat64Array([0.0, 0.0])
	var error: String

	func generic_power_for(score: int) -> float:
		return generic_power[0] + generic_power[1] * score

static func read_catalog(path: String, normalize: Callable, score: Callable) -> LoadResult:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		var result := LoadResult.new()
		result.error = "Cannot read catalog %s: %s" % [path, error_string(FileAccess.get_open_error())]
		return result
	return load_source(file.get_as_text(), normalize, score)

static func standard(word: String, score: int, power_bonus := 0.0) -> TowerDefinition:
	var entry := LexicalEntry.new()
	entry.word = word
	entry.score = score
	var definition := V2.standard_tower(entry)
	definition.upgrade = V2.generic_upgrade(entry, power_bonus)
	return definition

static func load_catalog(normalize: Callable, score: Callable) -> Dictionary[String, TowerDefinition]:
	return read_catalog("res://data/words.json", normalize, score).entries

static func load_source(source: String, normalize: Callable, score: Callable) -> LoadResult:
	var result := LoadResult.new()
	var parser := JSON.new()
	if parser.parse(source) != OK:
		result.error = "Catalog JSON line %d: %s" % [parser.get_error_line(), parser.get_error_message()]
		return result
	var parsed: Variant = parser.data
	if not parsed is Dictionary:
		result.error = "Catalog root must be an object"
		return result
	if parsed.get("version") != 2:
		result.error = "Catalog version must be 2"
		return result
	var loader := V2.new()
	result.entries = loader.convert(parsed, normalize, score)
	result.generic_power = loader.generic_power
	result.error = loader.error
	return result
