extends RefCounted

const AXES := [Vector2i.RIGHT, Vector2i.DOWN]
const FRACTION := 0.12
const CRITICAL := 0.08
const TIMED_EFFECTS := [
	"poison", "burn", "slow", "stun", "bleed", "chill", "wet", "oil",
	"vulnerability", "sunder", "root", "contagion", "volatile",
]

static func scan(occupancy: Dictionary[Vector2i, TowerInstance], lookup: Callable,
		affected := Vector2i(-1, -1), semantic := false, strength := 0.25) -> Array[Dictionary]:
	var words: Array[Dictionary] = []
	for start: Vector2i in occupancy:
		for axis: Vector2i in AXES:
			if affected.x >= 0 and Vector2(start - affected).cross(Vector2(axis)) != 0:
				continue
			if occupancy.has(start - axis):
				continue
			var cell := start
			var text := ""
			var members: Array[Vector2i] = []
			while occupancy.has(cell):
				text += occupancy[cell].definition.entry.word.left(1)
				members.append(cell)
				cell += axis
			if members.size() >= 3:
				var definition: TowerDefinition = lookup.call(text)
				if definition == null:
					continue
				if semantic:
					var rules := definition.elemental_rules
					var identity := rules.identity(text) if rules else null
					words.append({"text": text, "members": members, "axis": axis, "identity": identity,
						"upgrade": definition.upgrade, "strength": strength})
					continue
				var key := bonus_key(definition)
				words.append({"text": text, "members": members, "axis": axis, "key": key, "amount": CRITICAL if key == "critical" else FRACTION})
	return words

static func bonus_key(definition: TowerDefinition) -> String:
	var key := "damage"
	for behavior: GameplayBehavior in definition.behaviors:
		if behavior.overrides.critical > 0.0:
			return "critical"
		if behavior.delivery == "beam":
			key = "range"
		elif key != "range":
			for effect: String in TIMED_EFFECTS:
				if behavior.effects.has(effect) or (behavior.secondary != null and behavior.secondary.effects.has(effect)):
					key = "duration"
					break
	return key

static func bonuses_by_cell(words: Array[Dictionary]) -> Dictionary[Vector2i, Dictionary]:
	var bonuses: Dictionary[Vector2i, Dictionary] = {}
	for word in words:
		for cell: Vector2i in word["members"]:
			if not bonuses.has(cell):
				bonuses[cell] = {}
			if word.has("upgrade"):
				bonuses[cell][word.axis] = word.upgrade
				continue
			var key: String = word["key"]
			bonuses[cell][key] = float(bonuses[cell].get(key, 0.0)) + float(word["amount"])
	return bonuses

static func reconcile(occupancy: Dictionary[Vector2i, TowerInstance], words: Array[Dictionary]) -> void:
	var bonuses := bonuses_by_cell(words)
	for tower: TowerInstance in occupancy.values():
		tower.bonuses = bonuses.get(tower.cell, {})
		tower.resolve()

static func bonus_description(key: String) -> String:
	if key == "critical":
		return "+%d%% crit chance" % roundi(CRITICAL * 100.0)
	return "+%d%% %s" % [roundi(FRACTION * 100.0), key]

static func describe(word: Dictionary, include_bonus := true) -> String:
	var direction := "→" if word["axis"] == Vector2i.RIGHT else "↓"
	var caption := "%s %s" % [direction, word["text"]]
	if include_bonus:
		if word.get("identity") != null:
			var item: GameSession.ElementRules.Identity = word.identity
			caption += " · %s · +%.2f" % [
				GameSession.ElementRules.affinity_label(item.element, item.affinity),
				item.score * word.strength]
		elif word.has("upgrade"):
			caption += "  · %s%% upgrade" % (100 * word.strength)
		else:
			caption += "  " + bonus_description(word["key"])
	return caption
