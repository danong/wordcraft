class_name CampaignBalance
extends RefCounted

const ORIGINAL := "original-v3"
const ESCALATION := "escalation-v4"
const WORDPLAY := "wordplay-v5"
const OPPORTUNITY := "opportunity-v6"
const DEVELOPMENT := "development-v7"
const TIERS := "tiers-v8"
const ELEMENTAL := "tiers-v9"
const RANDOM_RACKS := "tiers-v10"
const INFLUENCE := "tiers-v11"
const DEFAULT := INFLUENCE

var influence: bool:
	get: return spec.get_slice(":", 0) == INFLUENCE

var random_racks: bool:
	get: return spec.get_slice(":", 0) in [RANDOM_RACKS, INFLUENCE]

var elemental: bool:
	get: return spec.get_slice(":", 0) in [ELEMENTAL, RANDOM_RACKS, INFLUENCE]

var initial: int:
	get: return _initial
var _initial := 4

var free_builds: int:
	get: return _free_builds
var _free_builds := 2

var fee: int:
	get: return _fee
var _fee := 1

var slot_power: float:
	get: return _slot_power
var _slot_power := 0.2

var late: float:
	get: return _late
var _late := 0.0


var draft: bool:
	get: return spec.get_slice(":", 0) in [OPPORTUNITY, DEVELOPMENT, TIERS,
		ELEMENTAL, RANDOM_RACKS, INFLUENCE]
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
	get: return spec.get_slice(":", 0) in [WORDPLAY, OPPORTUNITY, DEVELOPMENT, TIERS,
		ELEMENTAL, RANDOM_RACKS, INFLUENCE]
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

func _init(selector := DEFAULT) -> void:
	_spec = selector
	if elemental:
		_opening = 0
		_reward = 0
		_producer = 0
		_pool = 0
		_first = 10

static func parse(value: Variant) -> CampaignBalance:
	if not value is String:
		return null
	var parts: PackedStringArray = value.split(":")
	var rules := CampaignBalance.new(value)
	if parts[0] not in [DEVELOPMENT, TIERS, ELEMENTAL, RANDOM_RACKS, INFLUENCE]:
		rules._fee = 0
		rules._slot_power = 0.0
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
		ESCALATION, WORDPLAY, OPPORTUNITY, DEVELOPMENT, TIERS, ELEMENTAL, RANDOM_RACKS, INFLUENCE:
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
			"count", "health", "growth", "late", "slot_power":
				if key in ["count", "health"] and number < 0.25:
					return null
				rules.set("_" + key, number)
			"core", "first", "reward", "wildcard", "swap", "opening", "producer", "pool", "initial", "free_builds", "fee":
				if number != floorf(number) or (key == "core" and number == 0):
					return null
				rules.set("_" + key, int(number))
			_:
				return null
	return rules

func hp_multiplier(progress: float) -> float:
	return health * (1.0 + growth * progress * progress) * (1.0 + late * progress ** 3)
