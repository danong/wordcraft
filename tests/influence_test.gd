extends SceneTree

const Fixture := preload("res://tests/game_fixture.gd")
const Map := preload("res://src/default_level.gd")

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	_ranges()
	_placement()
	_combat()
	quit()

func _ranges() -> void:
	var totals: Dictionary[String, float] = {}
	for affinity in range(1, 10):
		var ink := ElementalInfluence.new("fire", affinity)
		if affinity < 4:
			ink.contribute(0, totals)
			assert(totals.is_empty())
		else:
			assert(ink.radius == (affinity - 1) * 0.5)
			assert(is_equal_approx(ink.strength, (affinity - 3) * 0.05))
	var fire := ElementalInfluence.new("fire", 9)
	fire.contribute(17, totals)
	assert(totals.is_empty())
	for i in 5:
		fire.contribute(16, totals)
	assert(is_equal_approx(totals.fire, 1.5))
	var wind := ElementalInfluence.new("wind", 4)
	wind.contribute(2, totals)
	wind.contribute(4, totals)
	assert(is_equal_approx(totals.wind, 0.05))

func _placement() -> void:
	var words := ["FIRE", "ICE", "RAIN", "EARTH", "WIND", "NUT", "DOG", "ANT"]
	var corpus := Fixture.local_corpus(words)
	for version in [CampaignBalance.RANDOM_RACKS, CampaignBalance.INFLUENCE]:
		var run := GameSession.new(Map.create(CampaignBalance.parse(version)), corpus, false)
		run.coins = 20
		for i in 3:
			assert(Fixture.place(run, words[i], Vector2i(6 + i, 1)).is_empty())
		var joint := run.towers[1]
		assert(joint.support_bonuses.is_empty())
		run.rack = "EARTH"
		var cell := Vector2i(9, 1)
		var preview := run.preview_placement("EARTH", cell)
		assert(joint.support_bonuses.is_empty())
		assert(run.place("EARTH", cell).is_empty())
		assert(preview.support == run.towers[3].support_bonuses)
		if version == CampaignBalance.RANDOM_RACKS:
			assert(joint.configuration.influence == null and preview.support.is_empty())
			continue
		assert(is_equal_approx(preview.support.earth, 0.09))
		assert(not preview.support.has("fire"))
		assert(is_equal_approx(joint.support_bonuses.fire, 0.15))
		assert(is_equal_approx(joint.support_bonuses.ice, 0.15))
		assert(is_equal_approx(joint.support_bonuses.water, 0.15))
		assert(joint.configuration.influence.radius == 2.5)
		var base := joint.configuration.behaviors[0].parameters
		var stats := joint.effective_configuration.behaviors[0].parameters
		assert(is_equal_approx(stats.reach, base.reach * 1.09))
		assert(is_equal_approx(stats.damage, base.damage * 1.15))
		assert(Fixture.place(run, "WIND", Vector2i(7, 0)).is_empty())
		assert(Fixture.place(run, "NUT", Vector2i(7, 2)).is_empty())
		assert(Fixture.place(run, "DOG", Vector2i(7, 3)).is_empty())
		assert(joint.configuration.influence.affinity == 9)
		assert(joint.configuration.influence.element == "ice")
		assert(is_equal_approx(joint.support_bonuses.wind, 0.25))
		var restored := GameSession.from_build_snapshot(run.build_snapshot(), corpus)
		assert(restored and restored.towers[1].support_bonuses == joint.support_bonuses)
		assert(Fixture.place(run, "ANT", Vector2i(7, 4)).is_empty())
		assert(joint.configuration.influence.affinity == 6)
		assert(not joint.support_bonuses.has("wind"))

func _combat() -> void:
	var run := GameSession.new(Map.create(), Fixture.local_corpus(["FIRE"]), false)
	assert(Fixture.place(run, "FIRE", Vector2i(1, 1)).is_empty())
	var source := run.towers[0]
	source.support_bonuses = {"water": 0.25, "ice": 0.5, "nature": 0.4,
		"lightning": 2.0, "wind": 12.0}
	source.effective_configuration = source.configuration.with_support(source.support_bonuses)
	var stats := source.effective_configuration.behaviors[0].parameters
	assert(is_equal_approx(stats.critical, 2.0))
	assert(stats.interval < TowerConfiguration.MIN_INTERVAL)
	var enemy := Fixture.stationary_enemy(PackedVector2Array([Vector2.ZERO, Vector2.RIGHT]), 0)
	run.combat.enemies.append(enemy)
	var hp := enemy.hp
	BehaviorExecution.tick(run.combat, source, 0.01, run.rng)
	assert(is_equal_approx(hp - enemy.hp, stats.damage * 2.6 * 0.78))
	assert(is_equal_approx(enemy.status.elemental.gauge, 3.75))
	assert(is_equal_approx(enemy.status.burn, 3.75 * 1.5))
	assert(is_equal_approx(enemy.status.burn_damage, stats.damage * 2.6 * 0.22 * 1.4))
	enemy.status.tick_control(4.0)
	assert(enemy.status.elemental.element == "fire")
	enemy.status.tick_control(2.0)
	assert(enemy.status.elemental.element == "")

	var status := enemy.status
	EffectResolution._mark(enemy, "fire", 1, 10, source, true)
	status.tick_damage(1.5)
	status.tick_control(1.5)
	EffectResolution._mark(enemy, "fire", 1, 20, source, true)
	assert(is_equal_approx(status.elemental.gauge, 1.25))
	assert(is_equal_approx(status.burn, 1.25 * 1.5))
	status.tick_damage(0.5)
	status.tick_control(0.5)
	assert(is_equal_approx(status.tick_damage(0.25).amount, 20 * 0.22 * 1.4 * 0.25))
