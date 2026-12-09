extends RefCounted

const AXES := [Vector2i.RIGHT, Vector2i.DOWN]
const FRACTION := 0.12
const CRITICAL := 0.08

static func scan(occupancy: Dictionary, lookup: Callable, affected := Vector2i(-1, -1)) -> Array[Dictionary]:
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
				text += str(occupancy[cell]["definition"]["word"]).left(1)
				members.append(cell)
				cell += axis
			if members.size() >= 3:
				var definition: Dictionary = lookup.call(text)
				if definition.is_empty():
					continue
				var key := bonus_key(definition)
				words.append({"text": text, "members": members, "axis": axis, "key": key, "amount": CRITICAL if key == "critical" else FRACTION})
	return words

static func bonus_key(definition: Dictionary) -> String:
	if definition["modifier"] == "critical":
		return "critical"
	if definition["delivery"] == "beam":
		return "range"
	var effects: Array = definition["effects"]
	for effect: String in ["poison", "burn", "slow", "stun"]:
		if effects.has(effect):
			return "duration"
	return "damage"

static func reconcile(occupancy: Dictionary, words: Array[Dictionary]) -> void:
	for tower: Dictionary in occupancy.values():
		tower["bonuses"] = {}
		tower["enchantments"] = []
	for word: Dictionary in words:
		for cell: Vector2i in word["members"]:
			var tower: Dictionary = occupancy[cell]
			var bonuses: Dictionary = tower["bonuses"]
			var key: String = word["key"]
			bonuses[key] = float(bonuses.get(key, 0.0)) + float(word["amount"])
			tower["enchantments"].append(word)

static func describe(word: Dictionary) -> String:
	var direction := "→" if word["axis"] == Vector2i.RIGHT else "↓"
	return "%s %s  +%d%% %s" % [direction, word["text"], roundi(float(word["amount"]) * 100), word["key"]]
