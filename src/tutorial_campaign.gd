extends RefCounted

const SEED := "HEY"
const RACKS := ["HEYFIRECAT", "ICEWINDART", "STONEMAPLE"]

static func level(rules: CampaignBalance) -> LevelDefinition:
	var waves: Array[LevelDefinition.Wave] = []
	for count in [4, 6, 8]:
		waves.append(LevelDefinition.Wave.new(count, 1.25, ["standard"], [1.0], 0.65))
	return LevelDefinition.create(Vector2i(10, 8),
		[[Vector2i(0, 2), Vector2i(7, 2), Vector2i(7, 5), Vector2i(0, 5)]],
		waves, 10, SEED, 123, {}, 124, 125, SEED, rules)
