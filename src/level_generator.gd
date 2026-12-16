extends RefCounted

const Routes := preload("res://src/generated_routes.gd")
const Terrain := preload("res://src/generated_terrain.gd")
const WordRules := preload("res://src/word_rules.gd")
const MAX_ATTEMPTS := 12

class Result:
	var level: LevelDefinition
	var score: int
	var attempts: int
	var used_fallback: bool

static func generate(raw: String, rules: CampaignBalance = CampaignBalance.new()) -> Result:
	var word := WordRules.normalize(raw)
	if word.is_empty() or word.length() > LevelDefinition.STARTING_RACK_CAPACITY:
		return null
	var result := Result.new()
	result.score = WordRules.score(word)
	var seed_value := spelling_seed(word)
	var route_rng := _stream(word, "route")
	var landscape := _dimensions(word.length())
	var transpose := route_rng.randf() < 0.25
	var size := Vector2i(landscape.y, landscape.x) if transpose else landscape
	var flip_x := route_rng.randf() < 0.5
	var flip_y := route_rng.randf() < 0.5
	var network: Routes.Network
	for attempt: int in MAX_ATTEMPTS:
		result.attempts += 1
		var routes := Routes.construct(landscape, route_rng)
		Routes.transform(routes, landscape, flip_x, flip_y, transpose)
		network = Routes.validate(size, routes)
		if network != null:
			break
	if network == null:
		result.used_fallback = true
		var routes := Routes.fallback(landscape)
		Routes.transform(routes, landscape, flip_x, flip_y, transpose)
		network = Routes.validate(size, routes)
		if network == null:
			push_error("Invalid generated-level fallback.")
			return null
	var tiles := Terrain.create(size, network, result.score, _stream(word, "terrain"))
	if rules.elemental:
		for cell: Vector2i in tiles:
			if tiles[cell] in [LevelDefinition.Terrain.GOLD,
					LevelDefinition.Terrain.BURN, LevelDefinition.Terrain.PSN]:
				tiles[cell] = LevelDefinition.Terrain.DMG
	result.level = LevelDefinition.create(size, network.routes, _waves(wave_count(word), result.score,
		_stream(word, "waves"), rules), rules.core, word, seed_value, tiles, spelling_seed(word + ":rack"),
		spelling_seed(word + ":combat"), word, rules)
	return result if result.level != null else null

static func wave_count(word: String) -> int:
	return word.length()

# 32-bit FNV-1a over ASCII bytes. Mask after each multiplication.
static func spelling_seed(ascii: String) -> int:
	var value := 2166136261
	for byte: int in ascii.to_ascii_buffer():
		value = ((value ^ byte) * 16777619) & 0xffffffff
	return value

static func _stream(word: String, domain: String) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = spelling_seed(word + ":" + domain)
	return rng

static func _dimensions(length: int) -> Vector2i:
	if length <= 4:
		return Vector2i(10, 8)
	if length <= 6:
		return Vector2i(12, 10)
	if length <= 8:
		return Vector2i(14, 12)
	return Vector2i(16, 12)

static func _waves(length: int, score: int, rng: RandomNumberGenerator, rules: CampaignBalance) -> Array[LevelDefinition.Wave]:
	var waves: Array[LevelDefinition.Wave] = []
	var difficulty := (score - 3) / (score + 15.0)
	var tiered := rules.spec.get_slice(":", 0) in [CampaignBalance.TIERS, CampaignBalance.ELEMENTAL]
	var tier := (length - 3) / 7.0
	if tiered:
		difficulty = 0.48 * tier + 0.16 * difficulty
	var mix := rng.randf_range(-0.03, 0.03)
	for index: int in length:
		var progress := float(index) / (length - 1)
		var count := 4 + roundi(2.0 * difficulty + progress * (7.0 + 0.6 * length + 5.0 * difficulty))
		var health := 0.90 + 0.28 * difficulty + progress * (1.45 + 0.9 * difficulty)
		if tiered:
			health *= 0.26 + 1.36 * tier + 0.38 * tier * tier * progress + 0.21 * maxi(0, length - 8)
		var kinds := PackedStringArray(["standard"])
		var cutoffs := PackedFloat64Array([1.0])
		if index > 0:
			var runner_share := 0.07 + 0.18 * progress + 0.12 * difficulty + mix
			kinds.insert(0, "runner")
			cutoffs.insert(0, runner_share)
			if progress >= 0.5:
				var tank_share := 0.03 + 0.09 * progress + 0.09 * difficulty - mix
				kinds.insert(0, "tank")
				cutoffs[0] += tank_share
				cutoffs.insert(0, tank_share)
		waves.append(LevelDefinition.Wave.new(roundi(count * rules.count), 0.92 - progress * 0.42, kinds,
			cutoffs, health * rules.hp_multiplier(progress), 1.0 + progress * 0.15))
	return waves
