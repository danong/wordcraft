class_name CampaignBalance
extends RefCounted

const DEFAULT := "tiers-v12"

var slot_power: float:
	get: return _slot_power
var _slot_power := 0.2

var late: float:
	get: return _late
var _late := 0.0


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
var _first := 10
static func parse(value: Variant) -> CampaignBalance:
	if not value is String:
		return null
	var parts: PackedStringArray = value.split(":")
	if parts[0] != DEFAULT:
		return null
	var rules := CampaignBalance.new()
	rules._spec = value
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
			"core", "first", "wildcard", "swap":
				if number != floorf(number) or (key == "core" and number == 0):
					return null
				rules.set("_" + key, int(number))
			_:
				return null
	return rules

func hp_multiplier(progress: float) -> float:
	return health * (1.0 + growth * progress * progress) * (1.0 + late * progress ** 3)
