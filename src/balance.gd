class_name CampaignBalance
extends RefCounted

const ORIGINAL := "original-v3"
const ESCALATION := "escalation-v4"
const WORDPLAY := "wordplay-v5"
const DEFAULT := "opportunity-v6"

var draft: bool:
	get: return spec.get_slice(":", 0) == DEFAULT
var opening: int:
	get: return _opening
var _opening := 2
var producer: int:
	get: return _producer
var _producer := 2
var pool: int:
	get: return _pool
var _pool := 4

var wordplay: bool:
	get: return spec.get_slice(":", 0) in [WORDPLAY, DEFAULT]
var wildcard: int:
	get: return _wildcard
var _wildcard := 3
var swap: int:
	get: return _swap
var _swap := 1

var spec: String:
	get: return _spec
var _spec := DEFAULT
var count: float:
	get: return _count
var _count := 1.5
var health: float:
	get: return _health
var _health := 3.0
var growth: float:
	get: return _growth
var _growth := 0.5
var core: int:
	get: return _core
var _core := 10
var first: int:
	get: return _first
var _first := 2
var reward: int:
	get: return _reward
var _reward := 2

static func parse(value: Variant) -> CampaignBalance:
	if not value is String:
		return null
	var parts: PackedStringArray = value.split(":")
	var rules := CampaignBalance.new()
	rules._spec = value
	if not rules.draft:
		rules._opening = 0
		rules._reward = 1
		rules._producer = -1
		rules._pool = -1
	match parts[0]:
		ORIGINAL:
			rules._count = 1.0
			rules._health = 1.0
			rules._growth = 0.0
			rules._core = 20
			rules._first = 0
			rules._reward = 0
		ESCALATION, WORDPLAY, DEFAULT:
			pass
		_:
			return null
	var seen := {}
	for part in parts.slice(1):
		var key := part.get_slice("=", 0)
		var raw := part.get_slice("=", 1)
		if part.count("=") != 1 or seen.has(key) or not raw.is_valid_float():
			return null
		seen[key] = true
		var number := raw.to_float()
		if not is_finite(number) or number < 0 or number > 100:
			return null
		match key:
			"count", "health", "growth":
				if key != "growth" and number < 0.25:
					return null
				rules.set("_" + key, number)
			"core", "first", "reward", "wildcard", "swap", "opening", "producer", "pool":
				if number != floorf(number) or (key == "core" and number == 0):
					return null
				rules.set("_" + key, int(number))
			_:
				return null
	return rules

func hp_multiplier(progress: float) -> float:
	return health * (1.0 + growth * progress * progress)
