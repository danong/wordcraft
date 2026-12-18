extends RefCounted

const SEED := "HEY"
const RACKS := ["HEYFIRECAT", "ICEWINDART", "STONEMAPLE"]

static func level(rules: CampaignBalance) -> LevelDefinition:
	var waves: Array[LevelDefinition.Wave] = []
	for index in 3:
		waves.append(LevelDefinition.Wave.new(4 + index * 2, 1.1, ["standard"], [1.0], 2.5 + index))
	return LevelDefinition.create(Vector2i(10, 8),
		[[Vector2i(0, 2), Vector2i(7, 2), Vector2i(7, 5), Vector2i(0, 5)]],
		waves, 10, SEED, 123, {}, 124, 125, SEED, rules)
