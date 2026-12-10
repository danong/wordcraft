extends RefCounted

const AXES := [Vector2i.RIGHT, Vector2i.DOWN]
const FRACTION := 0.12
const CRITICAL := 0.08
const TIMED_EFFECTS := [
	"poison", "burn", "slow", "stun", "bleed", "chill", "wet", "oil",
	"vulnerability", "sunder", "root", "contagion", "volatile",
]

static func scan(occupancy: Dictionary[Vector2i, TowerInstance], lookup: Callable,
		affected := Vector2i(-1, -1)) -> Array[Dictionary]:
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
				var key := bonus_key(definition)
				words.append({"text": text, "members": members, "axis": axis, "key": key, "amount": CRITICAL if key == "critical" else FRACTION})
	return words

static func bonus_key(definition: TowerDefinition) -> String:
	var key := "damage"
	for behavior: GameplayBehavior in definition.behaviors:
		if behavior.modifier == "critical" or (definition.upgrade != null and behavior.overrides.critical > 0.0):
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
			var key: String = word["key"]
			bonuses[cell][key] = float(bonuses[cell].get(key, 0.0)) + float(word["amount"])
	return bonuses

static func reconcile(occupancy: Dictionary[Vector2i, TowerInstance], words: Array[Dictionary]) -> void:
	var bonuses := bonuses_by_cell(words)
	for tower: TowerInstance in occupancy.values():
		tower.bonuses = bonuses.get(tower.cell, {})
		tower.resolve()

static func describe(word: Dictionary) -> String:
	var direction := "→" if word["axis"] == Vector2i.RIGHT else "↓"
	var amount := roundi(float(word["amount"]) * 100)
	if word["key"] == "critical":
		return "%s %s  +%d pp crit chance" % [direction, word["text"], amount]
	return "%s %s  +%d%% %s" % [direction, word["text"], amount, word["key"]]
