extends RefCounted

const TRIGGERS := {
	"periodic": GameplayBehavior.Trigger.PERIODIC, "on_hit": GameplayBehavior.Trigger.ON_HIT,
	"on_attack": GameplayBehavior.Trigger.ON_ATTACK, "on_kill": GameplayBehavior.Trigger.ON_KILL,
	"on_wave_clear": GameplayBehavior.Trigger.ON_WAVE_CLEAR, "passive": GameplayBehavior.Trigger.PASSIVE,
}
const TARGETS := {
	"none": GameplayBehavior.Targeting.NONE, "nearest_enemy": GameplayBehavior.Targeting.NEAREST_ENEMY,
	"hit_target": GameplayBehavior.Targeting.HIT_TARGET, "nearby_enemies": GameplayBehavior.Targeting.NEARBY_ENEMIES,
	"impact_area": GameplayBehavior.Targeting.IMPACT_AREA, "nearby_allies": GameplayBehavior.Targeting.NEARBY_ALLIES,
	"nearby_death": GameplayBehavior.Targeting.NEARBY_DEATH,
}
const IMPACT_EFFECTS := ["physical", "lightning", "pull", "rewind", "knockback"]
const STATUS_EFFECTS := ["poison", "burn", "bleed", "volatile", "slow", "stun", "chill",
	"wet", "oil", "vulnerability", "sunder", "root", "contagion"]
const INTENSITY_EFFECTS := ["poison", "burn", "bleed", "volatile"]
const DAMAGE_EFFECTS := ["physical", "lightning", "poison", "burn", "bleed"]
const SUPPORT_EFFECTS := ["attack_rate", "damage_boost", "range_boost", "behavior_rate"]
const PARAMETERS := ["damage", "interval", "reach", "radius", "duration", "intensity", "critical", "coin_amount"]

var generic_power := PackedFloat64Array()
var error: String
var _word_path: String
var _score: int

func convert(root: Dictionary, normalize: Callable, score: Callable) -> Dictionary[String, TowerDefinition]:
	if not _shape(root, ["version", "words", "fallback_power"], [], "root"):
		return {}
	generic_power = _coefficients(root["fallback_power"])
	if generic_power.size() != 2 or generic_power[0] < 0.0 or generic_power[1] < 0.0:
		_fail("fallback_power", "expected a nonnegative number or two nonnegative coefficients")
		return {}
	if not root["words"] is Array or root["words"].is_empty():
		_fail("words", "expected a nonempty array")
		return {}
	var entries: Dictionary[String, TowerDefinition] = {}
	for index: int in root["words"].size():
		var row: Variant = root["words"][index]
		_word_path = "words[%d]" % index
		if not _shape(row, ["word", "score", "definitions", "selected_sense", "tower", "upgrade"], ["zipf"], ""):
			return {}
		var word: Variant = row["word"]
		if not word is String or word.is_empty() or word != normalize.call(word):
			_fail("word", "expected an uppercase ASCII dictionary word of at least three letters")
			return {}
		_word_path += " (%s)" % word
		if entries.has(word):
			_fail("word", "duplicate word")
			return {}
		_score = score.call(word)
		if not _number(row["score"]) or row["score"] != _score:
			_fail("score", "expected Scrabble score %d" % _score)
			return {}
		var definitions: Variant = row["definitions"]
		if not definitions is Array or definitions.is_empty():
			_fail("definitions", "expected a nonempty array of definitions")
			return {}
		for definition: Variant in definitions:
			if not definition is String or definition.strip_edges().is_empty():
				_fail("definitions", "expected nonblank definition strings")
				return {}
		var sense: Variant = row["selected_sense"]
		if not _number(sense) or sense != floorf(sense) or sense < 0 or sense >= definitions.size():
			_fail("selected_sense", "expected an integer index into definitions")
			return {}
		var zipf: Variant = row.get("zipf", 0.0)
		if not _number(zipf) or zipf < 0.0 or zipf > 8.0:
			_fail("zipf", "expected a number from 0 to 8")
			return {}
		var entry := LexicalEntry.new()
		entry.word = word
		entry.score = _score
		entry.senses.assign(definitions)
		entry.selected_sense = int(sense)
		entry.zipf = float(zipf)
		var tower := _tower(row["tower"], entry)
		if tower == null:
			return {}
		tower.upgrade = _upgrade(row["upgrade"], entry)
		if tower.upgrade == null:
			return {}
		entries[word] = tower
	return entries

static func standard_tower(entry: LexicalEntry) -> TowerDefinition:
	entry.standard = true
	var behavior := GameplayBehavior.new()
	behavior.targeting = GameplayBehavior.Targeting.NEAREST_ENEMY
	behavior.delivery = "projectile"
	behavior.effects = ["physical"]
	var definition := TowerDefinition.new()
	definition.entry = entry
	definition.behaviors.append(behavior)
	return definition

static func generic_upgrade(entry: LexicalEntry, power: float) -> UpgradeDefinition:
	return UpgradeDefinition.with_power(entry.word, entry.score, power)

func _tower(raw: Variant, entry: LexicalEntry) -> TowerDefinition:
	if raw is String and raw == "generic":
		return standard_tower(entry)
	if not raw is Array or raw.is_empty():
		_fail("tower", "expected generic or a nonempty behavior array")
		return null
	var tower := TowerDefinition.new()
	tower.entry = entry
	if not _behaviors(raw, "tower", false, tower.behaviors):
		return null
	if not tower.behaviors.any(func(behavior: GameplayBehavior) -> bool: return not behavior.delivery.is_empty()):
		for index: int in tower.behaviors.size():
			var behavior := tower.behaviors[index]
			if behavior.trigger == GameplayBehavior.Trigger.ON_ATTACK or (
				behavior.trigger == GameplayBehavior.Trigger.ON_KILL and behavior.targeting == GameplayBehavior.Targeting.NONE):
				_fail("tower[%d].trigger" % index, "requires an attack on the tower")
				return null
	return tower

func _upgrade(raw: Variant, entry: LexicalEntry) -> UpgradeDefinition:
	var fallback := generic_power[0] + generic_power[1] * _score
	if not is_finite(fallback):
		_fail("fallback_power", "evaluated power must be finite")
		return null
	if raw is String and raw == "generic":
		return generic_upgrade(entry, fallback)
	if not _shape(raw, [], ["power", "modifiers", "pierce", "effects", "behaviors"], "upgrade"):
		return null
	var power := _value(raw.get("power", 0.0))
	if not is_finite(power) or power < 0.0:
		_fail("upgrade.power", "expected finite nonnegative evaluated power")
		return null
	var upgrade := generic_upgrade(entry, power)
	var modifiers: Variant = raw.get("modifiers", {})
	if not _shape(modifiers, [], PARAMETERS, "upgrade.modifiers"):
		return null
	for parameter: String in modifiers:
		var value := _value(modifiers[parameter])
		if not is_finite(value) or value <= 0.0:
			_fail("upgrade.modifiers." + parameter, "expected a positive evaluated bonus")
			return null
		upgrade.modifiers[parameter] = value
	var pierce: Variant = raw.get("pierce", false)
	if not pierce is bool:
		_fail("upgrade.pierce", "expected a boolean")
		return null
	upgrade.piercing = pierce
	if not _upgrade_effects(raw.get("effects", []), upgrade):
		return null
	if not _behaviors(raw.get("behaviors", []), "upgrade.behaviors", true, upgrade.added_behaviors):
		return null
	if power == 0.0 and not pierce and upgrade.modifiers.is_empty() and upgrade.effect_factors.is_empty() and upgrade.added_behaviors.is_empty():
		_fail("upgrade", "expected at least one upgrade contribution")
		return null
	return upgrade

func _upgrade_effects(effects: Variant, upgrade: UpgradeDefinition) -> bool:
	if not effects is Array:
		return _fail("upgrade.effects", "expected an array")
	for index: int in effects.size():
		var path := "upgrade.effects[%d]" % index
		var raw: Variant = effects[index]
		if not _shape(raw, ["effect"], ["parameters"], path):
			return false
		var effect: Variant = raw["effect"]
		if not effect is String or (effect not in IMPACT_EFFECTS and effect not in STATUS_EFFECTS):
			return _fail(path + ".effect", "expected a combat effect")
		if upgrade.effect_factors.has(effect):
			return _fail(path + ".effect", "duplicate effect " + effect)
		var allowed: Array = []
		if effect == "lightning":
			allowed.append("damage")
		if effect in STATUS_EFFECTS:
			allowed.append("duration")
		if effect in INTENSITY_EFFECTS:
			allowed.append("intensity")
		var factors := BehaviorParameters.new()
		if not _parameters(raw.get("parameters", {}), [], allowed, factors, path + ".parameters"):
			return false
		upgrade.effect_factors[effect] = factors
	return true

func _behaviors(rows: Variant, path: String, allow_hit: bool, result: Array[GameplayBehavior]) -> bool:
	if not rows is Array:
		return _fail(path, "expected a behavior array")
	for index: int in rows.size():
		var item_path := "%s[%d]" % [path, index]
		if rows.find(rows[index]) != index:
			return _fail(item_path, "duplicate behavior")
		var behavior := _behavior(rows[index], item_path, allow_hit)
		if behavior == null:
			return false
		result.append(behavior)
	return true

func _behavior(raw: Variant, path: String, allow_hit: bool, require_hit: bool = false) -> GameplayBehavior:
	if not _shape(raw, ["trigger", "targeting", "effects"],
		["delivery", "parameters", "pierce", "on_hit", "condition"], path):
		return null
	var trigger: Variant = raw["trigger"]
	var targeting: Variant = raw["targeting"]
	if not trigger is String or not TRIGGERS.has(trigger) or (require_hit and trigger != "on_hit"):
		_fail(path + ".trigger", "unsupported trigger")
		return null
	if not targeting is String or not TARGETS.has(targeting):
		_fail(path + ".targeting", "unsupported targeting")
		return null
	var effects: Variant = raw["effects"]
	if not effects is Array or effects.is_empty():
		_fail(path + ".effects", "expected a nonempty list of effects")
		return null
	for effect: Variant in effects:
		if not effect is String or effects.count(effect) != 1:
			_fail(path + ".effects", "expected unique effect names")
			return null
	var behavior := GameplayBehavior.new()
	behavior.trigger = TRIGGERS[trigger]
	behavior.targeting = TARGETS[targeting]
	behavior.effects.assign(effects)
	var required: Array = []
	var optional: Array = []
	if trigger == "periodic" and targeting == "nearest_enemy":
		var delivery: Variant = raw.get("delivery")
		if not delivery is String or not TowerConfiguration.TUNING.has(delivery):
			_fail(path + ".delivery", "expected a supported attack delivery")
			return null
		behavior.delivery = delivery
		if raw.has("pierce"):
			if delivery != "projectile" or not raw["pierce"] is bool:
				_fail(path + ".pierce", "expected a boolean on a projectile")
				return null
			if raw["pierce"]:
				behavior.modifier = "pierce"
		if raw.has("on_hit"):
			if delivery != "projectile":
				_fail(path + ".on_hit", "requires projectile delivery")
				return null
			behavior.secondary = _behavior(raw["on_hit"], path + ".on_hit", true, true)
			if behavior.secondary == null:
				return null
		optional = ["interval", "reach"]
		if delivery in ["pulse", "field", "chain"]:
			optional.append("radius")
		if effects.has("physical"):
			optional.append("critical")
		if effects.has("physical") or effects.has("lightning") or effects.has("knockback") or not _intersects(effects, DAMAGE_EFFECTS):
			optional.append("damage")
		if not _combat_parameters(effects, optional, path):
			return null
	elif trigger == "on_hit" and allow_hit and targeting in ["hit_target", "nearby_enemies", "impact_area"]:
		if _intersects(effects, ["pull", "rewind", "knockback"]) or (effects.has("physical") and targeting != "impact_area"):
			_fail(path + ".effects", "effect unsupported for on-hit targeting " + targeting)
			return null
		if targeting != "hit_target":
			required.append("radius")
		if effects.has("physical") or effects.has("lightning"):
			required.append("damage")
		if not _combat_parameters(effects, optional, path):
			return null
		var condition: Variant = raw.get("condition", "always")
		if condition not in ["always", "primary_already_poisoned"]:
			_fail(path + ".condition", "unsupported on-hit condition")
			return null
		if condition == "primary_already_poisoned":
			behavior.hit_condition = GameplayBehavior.HitCondition.PRIMARY_ALREADY_POISONED
	elif trigger == "passive" and targeting == "nearby_allies":
		for effect: String in effects:
			if effect not in SUPPORT_EFFECTS:
				_fail(path + ".effects", "unsupported support effect " + effect)
				return null
		required = ["radius", "intensity"]
	elif (targeting == "none" and trigger in ["periodic", "on_attack", "on_kill", "on_wave_clear"]) or (
		trigger == "on_kill" and targeting == "nearby_death"):
		if effects != ["coins"]:
			_fail(path + ".effects", "expected coins for this trigger and targeting")
			return null
		required = ["coin_amount"]
		if trigger == "periodic":
			required.append("interval")
		if targeting == "nearby_death":
			required.append("radius")
	else:
		_fail(path + ".targeting", "unsupported trigger and targeting combination")
		return null
	for key: String in ["delivery", "pierce", "on_hit"]:
		if raw.has(key) and behavior.delivery.is_empty():
			_fail(path + "." + key, "requires a periodic attack")
			return null
	if raw.has("condition") and trigger != "on_hit":
		_fail(path + ".condition", "requires on_hit trigger")
		return null
	if not _parameters(raw.get("parameters", {}), required, optional, behavior.overrides, path + ".parameters"):
		return null
	return behavior

func _combat_parameters(effects: Array, optional: Array, path: String) -> bool:
	for effect: String in effects:
		if effect not in IMPACT_EFFECTS and effect not in STATUS_EFFECTS:
			return _fail(path + ".effects", "unsupported combat effect " + effect)
	if _intersects(effects, STATUS_EFFECTS):
		optional.append("duration")
	if _intersects(effects, INTENSITY_EFFECTS):
		optional.append("intensity")
	return true

func _parameters(raw: Variant, required: Array, optional: Array, target: BehaviorParameters, path: String) -> bool:
	if not _shape(raw, required, optional, path):
		return false
	for parameter: String in raw:
		var value := _value(raw[parameter])
		if not is_finite(value) or (value < 0.0 or value > 1.0 if parameter == "critical" else value <= 0.0):
			return _fail(path + "." + parameter, "expected an evaluated probability from 0 to 1" if parameter == "critical" else "expected a positive evaluated value")
		target.set(parameter, value)
	return true

func _shape(value: Variant, required: Array, optional: Array, path: String) -> bool:
	if not value is Dictionary:
		return _fail(path, "expected an object")
	for key: Variant in value:
		if key not in required and key not in optional:
			return _fail(_field(path, str(key)), "unsupported field")
	for key: String in required:
		if not value.has(key):
			return _fail(_field(path, key), "required field")
	return true

func _value(raw: Variant) -> float:
	var coefficients := _coefficients(raw)
	return coefficients[0] + coefficients[1] * _score if coefficients.size() == 2 else NAN

static func _coefficients(raw: Variant) -> PackedFloat64Array:
	if _number(raw):
		return PackedFloat64Array([raw, 0.0])
	if raw is Array and raw.size() == 2 and _number(raw[0]) and _number(raw[1]):
		return PackedFloat64Array(raw)
	return PackedFloat64Array()

static func _number(raw: Variant) -> bool:
	return (raw is int or raw is float) and is_finite(float(raw))

static func _intersects(values: Array, options: Array) -> bool:
	for value: Variant in values:
		if value in options:
			return true
	return false

static func _field(path: String, name: String) -> String:
	if path.is_empty():
		return name
	return path + "." + name

func _fail(path: String, message: String) -> bool:
	error = "V2 %s: %s" % [_field(_word_path, path) if not path.is_empty() else _word_path, message]
	return false
