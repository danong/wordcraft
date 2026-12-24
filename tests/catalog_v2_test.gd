extends SceneTree

const Catalog := preload("res://src/semantic_catalog.gd")
const Fixture := preload("res://tests/game_fixture.gd")
const CATALOG := "res://tests/fixtures/catalog_v2.json"
const DICTIONARY := "res://tests/fixtures/dictionary_v2.txt"
const GENERATED_CATALOG := "res://tests/fixtures/catalog_v2_generated.json"
const GENERATED_DICTIONARY := "res://tests/fixtures/dictionary_v2_generated.txt"

var failures: Array[String] = []

func _initialize() -> void:
	_test_validation()
	_test_generated_catalog()
	for failure in failures:
		printerr("catalog_v2_test: " + failure)
	if failures.is_empty():
		print("catalog_v2_test: all checks passed")
	quit(0 if failures.is_empty() else 1)

func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)

func _test_validation() -> void:
	var source: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(CATALOG))
	var cases: Array = JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/catalog_v2_invalid.json"))
	for invalid: Dictionary in cases:
		var bad_row: Dictionary = source.words[0].duplicate(true)
		bad_row[invalid.field] = invalid.value
		var invalid_catalog := {"version": 2, "fallback_power": source.fallback_power, "words": [source.words[1], bad_row]}
		var result := Catalog.load_source(JSON.stringify(invalid_catalog), GameSession.normalize, GameSession.score)
		_check(result.entries.is_empty() and result.error.contains("SNIPER") and result.error.contains(invalid.error),
			"reject %s atomically with word and field, got %s" % [invalid.field, result.error])
	var duplicate := {"version": 2, "fallback_power": 0.1, "words": [source.words[0], source.words[0]]}
	var result := Catalog.load_source(JSON.stringify(duplicate), GameSession.normalize, GameSession.score)
	_check(result.entries.is_empty() and result.error.contains("SNIPER"), "reject duplicate word")
	duplicate.words.pop_back()
	duplicate.fallback_power = true
	result = Catalog.load_source(JSON.stringify(duplicate), GameSession.normalize, GameSession.score)
	_check(result.entries.is_empty() and result.error.contains("fallback_power"), "reject invalid fallback power")

func _test_generated_catalog() -> void:
	var result := Catalog.read_catalog(GENERATED_CATALOG, GameSession.normalize, GameSession.score)
	if not result.error.is_empty():
		_check(false, result.error)
		return
	var source: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(GENERATED_CATALOG))
	var session := Fixture.catalog_session(GENERATED_CATALOG, GENERATED_DICTIONARY)
	_check(result.error.is_empty() and session.corpus_ready and session.catalog.size() == source.words.size(),
		"load every generated V2 catalog row into a playable session")
