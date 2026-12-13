extends RefCounted

static func create(rules: CampaignBalance = CampaignBalance.new()) -> LevelDefinition:
	return LevelDefinition.create(Vector2i(14, 12), [
		[Vector2i(0, 2), Vector2i(5, 2), Vector2i(5, 5),
			Vector2i(9, 5), Vector2i(9, 6), Vector2i(13, 6)],
		[Vector2i(0, 9), Vector2i(3, 9), Vector2i(3, 7), Vector2i(7, 7),
			Vector2i(7, 10), Vector2i(11, 10), Vector2i(11, 6), Vector2i(13, 6)],
	], waves(rules), rules.core, "FIRESTONE", 42, {}, -1, -1, "", rules)

static func waves(rules: CampaignBalance = CampaignBalance.new()) -> Array[LevelDefinition.Wave]:
	var counts := [5, 7, 9, 11, 13, 15, 18, 21, 24, 28]
	var schedule: Array[LevelDefinition.Wave] = []
	for index: int in counts.size():
		var wave := index + 1
		var kinds := PackedStringArray(["standard"])
		var cutoffs := PackedFloat64Array([1.0])
		if wave >= 2:
			kinds.insert(0, "runner")
			cutoffs.insert(0, minf(0.5, 0.12 + float(wave) * 0.035))
		if wave >= 5:
			kinds.insert(0, "tank")
			cutoffs.insert(0, 0.18)
		var hp_scale := 1.0 + float(wave - 1) * 0.23 + 0.32 * maxf(0.0, float(wave - 6))
		var armor_bonus := {"tank": 1.0} if wave >= 8 else {}
		schedule.append(LevelDefinition.Wave.new(roundi(counts[index] * rules.count),
			maxf(0.28, 0.92 - float(index) * 0.055), kinds, cutoffs,
			hp_scale * rules.hp_multiplier(float(index) / (counts.size() - 1)), 1.0 + float(index) * 0.025, armor_bonus))
	return schedule
