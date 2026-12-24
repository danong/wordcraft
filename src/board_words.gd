extends RefCounted

const AXES := [Vector2i.RIGHT, Vector2i.DOWN]
static func scan(occupancy: Dictionary[Vector2i, TowerInstance], lookup: Callable,
		affected := Vector2i(-1, -1), strength := 0.25) -> Array[Dictionary]:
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
				var identity := definition.elemental_rules.identity(text)
				words.append({"text": text, "members": members, "axis": axis, "identity": identity,
					"upgrade": definition.upgrade, "strength": strength})
	return words

static func bonuses_by_cell(words: Array[Dictionary]) -> Dictionary[Vector2i, Dictionary]:
	var bonuses: Dictionary[Vector2i, Dictionary] = {}
	for word in words:
		for cell: Vector2i in word["members"]:
			if not bonuses.has(cell):
				bonuses[cell] = {}
			bonuses[cell][word.axis] = word.upgrade
	return bonuses

static func reconcile(occupancy: Dictionary[Vector2i, TowerInstance], words: Array[Dictionary]) -> void:
	var bonuses := bonuses_by_cell(words)
	for tower: TowerInstance in occupancy.values():
		tower.bonuses = bonuses.get(tower.cell, {})
		tower.resolve()

static func describe(word: Dictionary, include_bonus := true) -> String:
	var direction := "→" if word["axis"] == Vector2i.RIGHT else "↓"
	var caption := "%s %s" % [direction, word["text"]]
	if include_bonus:
		var item: GameSession.ElementRules.Identity = word.identity
		caption += " · %s · +%.2f" % [
			GameSession.ElementRules.affinity_label(item.element, item.affinity),
			item.score * word.strength]
	return caption
