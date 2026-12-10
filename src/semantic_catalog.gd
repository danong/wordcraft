extends RefCounted

const EFFECTS := ["physical", "poison", "burn", "slow", "knockback", "stun"]
const Trigger := GameplayBehavior.Trigger

const UTILITY_FIXTURES := {
	"BANK": {"trigger": Trigger.ON_WAVE_CLEAR, "coins": 5.0},
	"MINT": {"trigger": Trigger.PERIODIC, "coins": 1.0, "interval": 3.0},
	"THIEF": {"trigger": Trigger.ON_ATTACK, "coins": 0.35, "combat": true},
	"BOUNTY": {"trigger": Trigger.ON_KILL, "coins": 1.0, "combat": true},
	"HARVEST": {"trigger": Trigger.ON_KILL, "coins": 0.75, "radius": 2.75},
	"METRONOME": {"support": "attack_rate", "radius": 2.75, "bonus": 0.25},
	"COACH": {"support": "damage_boost", "radius": 2.5, "bonus": 0.20, "combat": true},
	"LOOKOUT": {"support": "range_boost", "radius": 2.75, "bonus": 0.20},
	"RHYTHM": {"support": "behavior_rate", "radius": 2.75, "bonus": 0.20},
}

# Curated playtest fixtures overlay the generated mechanics while retaining lexical metadata.
const COMBAT_FIXTURES := {
	"ACID": {"delivery": "projectile", "effects": ["sunder", "physical"]},
	"BOMB": {"delivery": "pulse", "effects": ["volatile", "physical"]},
	"FART": {"delivery": "aura", "effects": ["poison"]},
	"FRAIL": {"delivery": "aura", "effects": ["vulnerability"]},
	"ICE": {"delivery": "projectile", "effects": ["physical", "chill"]},
	"OIL": {"delivery": "pulse", "effects": ["oil"]},
	"RAZOR": {"delivery": "projectile", "effects": ["physical", "bleed"]},
	"ROOT": {"delivery": "pulse", "effects": ["root"]},
	"STORM": {"delivery": "chain", "effects": ["lightning"]},
	"SWARM": {"delivery": "swarm", "effects": ["physical"]},
	"VOLCANO": {"delivery": "field", "effects": ["physical", "burn"]},
	"WATER": {"delivery": "aura", "effects": ["wet"]},
	"WET": {"delivery": "pulse", "effects": ["wet"]},
}

static func load_catalog(normalize: Callable, score: Callable) -> Dictionary[String, TowerDefinition]:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/words.json"))
	var entries: Dictionary[String, TowerDefinition] = {}
	if not parsed is Dictionary or parsed.get("version") != 1 or not parsed.get("words") is Array:
		return entries
	for value: Variant in parsed["words"]:
		if not value is Dictionary:
			return {}
		var word: Variant = value.get("word")
		if not word is String or word.is_empty() or word != normalize.call(word) or entries.has(word):
			return {}
		if value.get("score") != score.call(word) or not value.get("definitions") is Array or value["definitions"].is_empty():
			return {}
		for sense: Variant in value["definitions"]:
			if not sense is String:
				return {}
		if not value.get("effects") is Array or not value.get("delivery") is String or not value.get("modifier") is String:
			return {}
		var selected_sense := int(value.get("selected_sense", 0))
		if selected_sense < 0 or selected_sense >= value["definitions"].size():
			return {}
		if not _compatible(value["effects"], value["delivery"], value["modifier"]):
			return {}
		entries[word] = _with_fixture(value)
	return entries

static func standard(word: String, score: int, dictionary_only: bool = true) -> TowerDefinition:
	return _with_fixture({
		"word": word,
		"score": score,
		"definitions": [],
		"effects": ["physical"],
		"delivery": "projectile",
		"modifier": "",
		"standard": dictionary_only,
	})

static func _with_fixture(row: Dictionary) -> TowerDefinition:
	if UTILITY_FIXTURES.has(row["word"]):
		return _with_utility_fixture(row, UTILITY_FIXTURES[row["word"]])
	var fixture: Dictionary = COMBAT_FIXTURES.get(row["word"], {})
	if fixture.is_empty():
		return from_catalog(row)
	var configured := row.duplicate()
	configured["standard"] = false
	configured["modifier"] = ""
	configured.merge(fixture, true)
	return from_catalog(configured)

static func _with_utility_fixture(row: Dictionary, fixture: Dictionary) -> TowerDefinition:
	var configured := row.duplicate()
	configured["standard"] = false
	configured["delivery"] = "projectile"
	configured["effects"] = ["physical"]
	configured["modifier"] = ""
	var definition := from_catalog(configured)
	if not fixture.get("combat", false):
		definition.behaviors.clear()
	if fixture.has("coins"):
		definition.behaviors.append(GameplayBehavior.generate_coins(fixture["trigger"], fixture["coins"],
			fixture.get("interval", 0.0), fixture.get("radius", 0.0)))
	if fixture.has("support"):
		definition.behaviors.append(GameplayBehavior.support(fixture["support"], fixture["radius"], fixture["bonus"]))
	return definition

static func from_catalog(row: Dictionary) -> TowerDefinition:
	var definition := TowerDefinition.new()
	var entry_data := LexicalEntry.new()
	entry_data.word = row.get("word", "")
	entry_data.score = int(row.get("score", 5))
	entry_data.senses.assign(row.get("definitions", []))
	entry_data.selected_sense = int(row.get("selected_sense", 0))
	entry_data.standard = row.get("standard", false)
	entry_data.zipf = float(row.get("zipf", 0.0))
	definition.entry = entry_data
	var behavior := GameplayBehavior.new()
	behavior.targeting = GameplayBehavior.Targeting.NEAREST_ENEMY
	behavior.delivery = row.get("delivery", "projectile")
	behavior.effects.assign(row.get("effects", ["physical"]))
	behavior.modifier = row.get("modifier", "")
	var overrides := behavior.overrides
	overrides.damage = float(row.get("damage", NAN))
	overrides.interval = float(row.get("interval", NAN))
	overrides.reach = float(row.get("range", NAN))
	overrides.radius = float(row.get("radius", NAN))
	overrides.duration = float(row.get("duration", NAN))
	overrides.critical = float(row.get("critical", NAN))
	if behavior.modifier == "spread":
		behavior.secondary = GameplayBehavior.new()
		behavior.secondary.trigger = GameplayBehavior.Trigger.ON_HIT
		behavior.secondary.hit_condition = GameplayBehavior.HitCondition.PRIMARY_ALREADY_POISONED
		behavior.secondary.targeting = GameplayBehavior.Targeting.NEARBY_ENEMIES
		behavior.secondary.effects.assign(["poison"])
		behavior.secondary.overrides.radius = 1.25
		behavior.secondary.overrides.intensity = 0.55
	definition.behaviors.append(behavior)
	return definition

static func _compatible(effects: Array, delivery: String, modifier: String) -> bool:
	if effects.is_empty() or effects.size() > 2 or not TowerConfiguration.TUNING.has(delivery):
		return false
	for effect: Variant in effects:
		if not effect is String or not EFFECTS.has(effect) or effects.count(effect) > 1:
			return false
	match modifier:
		"": return true
		"critical": return delivery == "projectile" and effects.has("physical")
		"pierce": return delivery == "projectile"
		"spread": return delivery == "projectile" and effects.has("poison")
		_: return false
