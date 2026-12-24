class_name LibraryUpgrades
extends RefCounted

const ROOMS := ["Archives", "Workshop", "Laboratory"]
const TIERS := [
	[
		{"rack": "+1 rack capacity", "blank": "Starting wildcard", "ink": "+3 starting Ink"},
		{"reroll": "Reroll −2 Ink", "swap": "Swap −1 Ink", "wildcard": "Wildcard −1 Ink"},
		{"sale": "Sales +1 Ink", "hint": "Paid hints −1 Ink", "expand": "Expansion −2 Ink"},
	],
	[
		{"damage": "+10% damage", "reach": "+10% range", "interval": "+10% attack rate"},
		{"radius": "+15% area radius", "board": "+15% board bonus",
			"physical_critical": "+5 pp physical crit"},
		{"projectile": "+10% projectile damage", "beam": "+10% beam damage",
			"relocate": "One free relocation"},
	],
	[
		{"burn": "+10% burn damage", "poison": "+10% poison damage", "slow": "+10% slow duration"},
		{"water": "+10% Water gauge", "lightning": "+10% Lightning gauge",
			"chill": "+10% chill duration"},
		{"sunder": "+10% sunder duration", "knockback": "+10% Wind knockback",
			"conduct": "Conduct jumps to dry foes"},
	],
]
const TOWER := {
	"damage": 0.1, "reach": 0.1, "interval": 0.1, "radius": 0.15, "board": 0.15,
	"physical_critical": 0.05, "projectile": 0.1, "beam": 0.1,
	"burn": 0.1, "poison": 0.1, "slow": 0.1, "water": 0.1, "lightning": 0.1,
	"chill": 0.1, "sunder": 0.1, "knockback": 0.1, "conduct": 1.0,
}

static func valid(value: Variant) -> bool:
	if not value is Dictionary:
		return false
	for key: Variant in value:
		if not key is String or key not in ["0", "1", "2", "3", "4", "5", "6", "7", "8"]:
			return false
		var slot := int(key)
		if not value[key] is String or not TIERS[floori(slot / 3.0)][slot % 3].has(value[key]):
			return false
	return true
