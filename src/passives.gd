extends RefCounted

# Presentation and additive composition inputs. IDs are stored in build checkpoints.
const BUFFS := {
	"Crosswords": ["Double board enchantments", {"board": 1.0}],
	"Shorthand": ["3-letter towers +60% power", {"short": 0.6}],
	"Workshop": ["Installed upgrades +75% strength", {"installed": 0.75}],
	"Patron": ["Income caps +1 per tower, +2 total", {"producer": 1, "pool": 2}],
	"Ballistics": ["+35% attack range", {"reach": 0.35}],
	"Epic": ["6+ letter towers +120% power", {"long": 1.2}],
}
const PERKS := {
	"Tempo": ["+18% attack and payout rate", {"interval": 0.18}],
	"Focus": ["+15% attack range", {"reach": 0.15}],
	"Embers": ["+30% effect intensity", {"intensity": 0.3}],
	"Echo": ["+25% duration", {"duration": 0.25}],
	"Edge": ["+20% impact damage", {"damage": 0.2}],
	"Fortune": ["+15% physical crit chance", {"critical": 0.15}],
	"Orbit": ["+30% area and support radius", {"radius": 0.3}],
	"Script": ["+50% board enchantments", {"board": 0.5}],
}
const COSTS := [5, 10, 15, 20]

static func offers(seed_value: int) -> Array[String]:
	var random := RandomNumberGenerator.new()
	random.seed = seed_value ^ 0x42554646
	var pool := BUFFS.keys()
	var result: Array[String] = []
	for index in 3:
		result.append(pool.pop_at(random.randi_range(0, pool.size() - 1)))
	return result

static func buff_entry(id: String, rules: CampaignBalance) -> Array:
	if id == "Patron" and rules.producer < 0:
		return ["Double tower income", {"coin_amount": 1.0}]
	return BUFFS[id]

static func effects(buff: String, perks: Array[String], rules: CampaignBalance) -> Dictionary:
	var totals := {}
	for id in perks + [buff]:
		if id.is_empty():
			continue
		var entry: Array = buff_entry(id, rules) if id == buff else PERKS[id]
		for key: String in entry[1]:
			totals[key] = totals.get(key, 0.0) + entry[1][key]
	return totals
