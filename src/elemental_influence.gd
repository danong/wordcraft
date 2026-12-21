class_name ElementalInfluence
extends RefCounted

# Values are additive fractions per point starting at the threshold, never
# multipliers of a neighboring tower's already supported configuration.
const THRESHOLD := 4
const STEP := {
	"fire": 0.05, "wind": 0.05, "earth": 0.03, "lightning": 0.02,
	"water": 0.05, "ice": 0.05, "nature": 0.10,
}
const LABEL := {
	"fire": "damage", "wind": "attack speed", "earth": "range",
	"lightning": "critical chance", "water": "elemental application",
	"ice": "status duration", "nature": "damage over time",
}

var element: String
var affinity: int
var radius := 0.0
var strength := 0.0

func _init(active: String, points: int) -> void:
	element = active
	affinity = points
	if points >= THRESHOLD:
		radius = 1.5 + (points - THRESHOLD) * 0.5
		strength = STEP[active] * (points - THRESHOLD + 1)

func contribute(distance_squared: int, totals: Dictionary[String, float]) -> void:
	if radius > 0 and distance_squared <= radius * radius:
		totals[element] = totals.get(element, 0.0) + strength

static func describe(key: String, value: float) -> String:
	var unit := " pp" if key == "lightning" else "%"
	return "+%.0f%s %s" % [value * 100, unit, LABEL[key]]
