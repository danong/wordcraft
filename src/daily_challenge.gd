class_name DailyChallenge
extends RefCounted

const Generator := preload("res://src/level_generator.gd")
const WordRules := preload("res://src/word_rules.gd")
const RULESET := GameSession.RULESET
const SEED_SCHEDULE_VERSION := 1
const SEEDS := ["OWL", "FOX", "MINT", "WAVE", "STONE", "QUARTZ", "ORCHID",
	"VOLCANO", "UMBRELLA", "HONEYCOMB", "FIRESTORMS"]

var date: String
var seed: String
var score: int
var length: int

func _init(utc_date: String) -> void:
	date = utc_date
	seed = SEEDS[Generator.spelling_seed(identifier(date, SEED_SCHEDULE_VERSION)) % SEEDS.size()]
	score = WordRules.score(seed)
	length = Generator.wave_count(seed)

static func utc_date() -> String:
	return Time.get_date_string_from_system(true)

static func identifier(day: String, ruleset: int) -> String:
	return "%s / v%d" % [day, ruleset]

static func valid_date(raw: Variant) -> bool:
	if not raw is String or raw.length() != 10:
		return false
	var year: int = raw.substr(0, 4).to_int()
	var month: int = raw.substr(5, 2).to_int()
	var day: int = raw.substr(8, 2).to_int()
	if year < 1 or month < 1 or month > 12 or raw != "%04d-%02d-%02d" % [year, month, day]:
		return false
	var days := [31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31]
	var leap := year % 4 == 0 and (year % 100 != 0 or year % 400 == 0)
	return day >= 1 and day <= days[month - 1] + int(month == 2 and leap)
