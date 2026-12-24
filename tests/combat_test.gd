extends SceneTree

const DefaultLevel := preload("res://src/default_level.gd")

const CombatRuntime = preload("../src/combat.gd")
const SemanticCatalog = preload("../src/semantic_catalog.gd")
const Fixture := preload("res://tests/game_fixture.gd")
const FIXED_STEP := 1.0 / 60.0
var failures: Array[String] = []

func _initialize() -> void:
	_test_feedback()
	_test_stats()
	_test_multi_effect_budget()
	_test_wave_lifecycle()
	_test_status_and_loss()
	_test_composable_tower_effects()
	_test_spread_and_attribution()
	_test_upgrade_resolution()
	_test_status_interactions()
	_test_anchors_and_rewind()
	_test_friendly_support()
	_test_ten_wave_victory()
	if failures.is_empty():
		print("combat_test: all checks passed")
		quit(0)
	else:
		for failure in failures:
			printerr("combat_test: " + failure)
		quit(1)

func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)

func _test_multi_effect_budget() -> void:
	var base := TowerConfiguration.resolve(Fixture.attack_definition({"effects": ["physical"]}), {})
	var pair := TowerConfiguration.resolve(Fixture.attack_definition({"effects": ["physical", "slow"]}), {})
	var trio := TowerConfiguration.resolve(Fixture.attack_definition({"effects": ["physical", "slow", "burn"]}), {})
	var pair_damage := pair.behaviors[0].parameters.damage
	_check(pair_damage < base.behaviors[0].parameters.damage
		and is_equal_approx(trio.behaviors[0].parameters.damage, pair_damage),
		"adding a third effect does not bypass the shared attack budget")

func _test_stats() -> void:
	var result := TowerConfiguration.resolve(Fixture.attack_definition(
		{"damage": 10.0, "interval": 2.0, "range": 4.0, "duration": 3.0, "critical": 0.1}),
		{"damage": 0.25, "range": 0.5, "duration": 1.0, "critical": 0.2}
	).behaviors[0].parameters
	_check(is_equal_approx(result.damage, 12.5), "damage bonus should be additive percentage")
	_check(is_equal_approx(result.reach, 6.0), "range bonus should be additive percentage")
	_check(is_equal_approx(result.duration, 6.0), "duration bonus should be additive percentage")
	_check(is_equal_approx(result.critical, 0.3), "critical bonus should add points")
	_check(is_equal_approx(result.interval, 2.0), "interval should remain unchanged")

func _straight_path(length: int) -> PackedVector2Array:
	var path := PackedVector2Array()
	for x: int in range(length):
		path.append(Vector2(x, 0))
	return path

func _test_friendly_support() -> void:
	var path := _straight_path(30)
	var combat := _combat_fixture(path)
	var shooter := TowerInstance.new(Vector2i.ZERO, Fixture.attack_definition(
		{"damage": 10.0, "range": 2.0, "interval": 1.0}))
	var lookout := TowerInstance.new(Vector2i(0, 1), Fixture.mechanics_corpus().definition_for("LOOKOUT"))
	var metronome := TowerInstance.new(Vector2i(0, 2), Fixture.mechanics_corpus().definition_for("METRONOME"))
	var coach := TowerInstance.new(Vector2i(1, 2), Fixture.mechanics_corpus().definition_for("COACH"))
	coach.cooldowns[0] = 10.0
	var enemy := Fixture.spawn_enemy(combat, path, 2.3)
	var towers: Array[TowerInstance] = [shooter, lookout, metronome, coach]
	TowerConfiguration.refresh_support(towers)
	var effective := shooter.effective_configuration
	combat.step(FIXED_STEP, towers)
	_check(combat.events.size() == 1 and combat.events[0].source == shooter and is_equal_approx(enemy.hp, 88.0),
		"nearby range and damage support lets a shot land with bonus damage")
	combat.step(FIXED_STEP, towers)
	_check(shooter.effective_configuration == effective, "fixed ticks reuse the effective configuration")
	_check(shooter.cooldowns[0] < 1.0 - FIXED_STEP, "METRONOME advances an ally's attack cooldown faster")
	_check(not metronome.support_bonuses.has("attack_rate"), "a friendly aura excludes its own tower")
func _test_wave_lifecycle() -> void:
	var combat := CombatRuntime.new()
	combat.setup([_straight_path(100)], 44, DefaultLevel.waves(), 20)
	combat.start_wave()
	_check(combat.wave == 1, "first wave should start at one")
	_check(combat.active, "combat should become active")
	_check(combat.core == 20, "core should start at 20")
	combat.start_wave()
	_check(combat.wave == 1, "cannot start a second active wave")
	for _i in range(80):
		combat.step(0.5, [])
	_check(combat.active, "long route should keep the wave active")
	_check(combat.enemies.size() > 0, "spawned enemies should move along the route")
	if not combat.enemies.is_empty():
		_check(combat.enemies[0].progress > 0.0, "enemy progresses along the path")
		_check(["standard", "runner", "tank"].has(combat.enemies[0].kind), "enemy should use a supported archetype")

func _test_status_and_loss() -> void:
	var combat := CombatRuntime.new()
	combat.setup([PackedVector2Array([Vector2(0, 0), Vector2(1, 0)])], 7, DefaultLevel.waves(), 20)
	combat.core = 1
	combat.start_wave()
	for _i in range(100):
		combat.step(0.5, [])
	_check(combat.core < 20, "leaks should reduce core health")
	_check(combat.outcome == "lost", "zero core health should end combat as a loss")

func _test_composable_tower_effects() -> void:
	var combat := CombatRuntime.new()
	combat.setup([_straight_path(100)], 8, DefaultLevel.waves(), 20)
	combat.start_wave()
	var tower := TowerInstance.new(Vector2i.ZERO, Fixture.attack_definition(
		{"score": 8, "effects": ["poison", "burn"], "delivery": "aura", "interval": 0.12}))
	var towers: Array[TowerInstance] = [tower]
	for tick: int in range(72):
		combat.step(1.0 / 60.0, towers)
	_check(not combat.enemies.is_empty(), "aura target should spawn and survive initial damage")
	if not combat.enemies.is_empty():
		var target := combat.enemies[0]
		var was_damaged := target.hp < target.max_hp
		target.hp = 100.0
		_check(target.status.poison_stacks.size() > 1, "poison should stack")
		_check(target.status.burn > 0.0 and was_damaged, "burn should apply and damage the target")
		towers.clear()
		for tick: int in range(190):
			combat.step(1.0 / 60.0, towers)
		_check(target.status.poison_stacks.is_empty() and target.status.burn == 0.0, "statuses should expire")
	var stronger := TowerConfiguration.resolve(Fixture.attack_definition({"score": 12}), {})
	var weaker := TowerConfiguration.resolve(Fixture.attack_definition({"score": 6}), {})
	_check(stronger.behaviors[0].parameters.damage > weaker.behaviors[0].parameters.damage, "score increases available power")

func _test_ten_wave_victory() -> void:
	var combat := CombatRuntime.new()
	combat.setup([_straight_path(50)], 99, DefaultLevel.waves(), 20)
	var towers: Array[TowerInstance] = [TowerInstance.new(Vector2i.ZERO, Fixture.attack_definition(
		{"score": 1000, "range": 10.0, "interval": 0.12}))]
	var cleared_waves: Array[int] = []
	for _i in range(1000):
		if not combat.active and combat.outcome.is_empty() and combat.wave < 10:
			combat.start_wave()
		combat.step(0.5, towers)
		for event in combat.events:
			if event.kind == GameplayEvent.Kind.WAVE_CLEAR:
				cleared_waves.append(event.wave)
				_check(event.source == null and event.target == null, "wave clear has no spatial target or tower source")
		if not combat.outcome.is_empty():
			break
	_check(cleared_waves == [1, 2, 3, 4, 5, 6, 7, 8, 9, 10], "each cleared wave emits one ordered event")
	_check(combat.wave == 10, "combat should schedule ten progressively harder waves")
	_check(combat.outcome == "won", "clearing wave ten should win")

func _test_spread_and_attribution() -> void:
	var combat := CombatRuntime.new()
	var path := _straight_path(100)
	combat.setup([path], 8, DefaultLevel.waves(), 20)
	combat.start_wave()
	var definition := Fixture.attack_definition({"effects": ["poison"], "modifier": "spread", "interval": 0.12})
	var second := Fixture.attack_definition({"effects": ["slow"], "interval": 2.0})
	definition.behaviors.append(second.behaviors[0])
	var tower := TowerInstance.new(Vector2i.ZERO, definition)
	var towers: Array[TowerInstance] = [tower]
	for offset in [0.5, 1.0]:
		var enemy := CombatRuntime.Enemy.new()
		enemy.route = path
		enemy.progress = offset
		enemy.sync_position()
		enemy.hp = 100.0
		combat.enemies.append(enemy)
	var primary := combat.enemies[0]
	var neighbor := combat.enemies[1]
	combat.step(1.0 / 60.0, towers)
	_check(combat.events.size() == 2 and primary.status.slow > 0.0,
		"both ready behaviors execute in definition order")
	_check(primary.status.poison > 0.0 and neighbor.status.poison == 0.0,
		"spread requires poison before the primary hit")
	combat.step(0.15, towers)
	_check(neighbor.status.poison > 0.0 and combat.events.size() == 1,
		"secondary poison does not emit a hit or advance the slow cooldown")
	neighbor.hp = 0.001
	combat.step(1.0 / 60.0, towers)
	_check(combat.events.size() == 1, "a status death emits one event")
	if combat.events.size() == 1:
		var event := combat.events[0]
		_check(event.kind == GameplayEvent.Kind.KILL and event.source == tower and event.target == neighbor,
			"spread poison credits the originating tower")

func _test_upgrade_resolution() -> void:
	var fire := Fixture.attack_definition({"word": "FIRE", "score": 7, "effects": ["burn", "physical"]})
	var rapid := Fixture.authored_upgrade("RAPID")
	var chilling := Fixture.authored_upgrade("CHILLING")
	var venomous := Fixture.authored_upgrade("VENOMOUS")
	var bonuses := {"damage": 0.12, "duration": 0.12}
	var base := TowerConfiguration.resolve(fire, bonuses).behaviors[0]
	var upgraded := TowerConfiguration.resolve(fire, bonuses, [venomous, rapid, chilling]).behaviors[0]
	var reordered := TowerConfiguration.resolve(fire, bonuses, [chilling, venomous, rapid]).behaviors[0]
	_check(upgraded.behavior.effects.size() == 5 and upgraded.behavior.effects.has("chill") and fire.behaviors[0].effects == ["burn", "physical"],
		"status upgrades add ordered effects without mutating the base")
	_check(upgraded.behavior.effects == reordered.behavior.effects and upgraded.parameters.damage == reordered.parameters.damage
		and upgraded.parameters.interval == reordered.parameters.interval
		and upgraded.parameters_for("poison").duration == reordered.parameters_for("poison").duration,
		"upgrade permutations yield identical mechanics and numerical parameters")
	_check(is_equal_approx(upgraded.parameters.damage, base.parameters.damage * (1.0 + rapid.power_bonus + chilling.power_bonus + venomous.power_bonus)),
		"additive upgrade power multiplies the enchanted damage")
	_check(upgraded.parameters.interval < base.parameters.interval and upgraded.parameters_for("slow").duration > 0.0,
		"RAPID and CHILLING change cadence and provide a slow")
	var ordinary := TowerConfiguration.resolve(fire, bonuses, [UpgradeDefinition.with_power("CAT", 5, Fixture.generic_power(5))]).behaviors[0]
	var stronger := TowerConfiguration.resolve(fire, bonuses, [UpgradeDefinition.with_power("QUIZ", 22, Fixture.generic_power(22))]).behaviors[0]
	_check(base.parameters.damage < ordinary.parameters.damage and ordinary.parameters.damage < stronger.parameters.damage,
		"generic upgrades boost power with Scrabble score")
	var blizzard := Fixture.attack_definition({"delivery": "aura", "effects": ["slow", "physical"]})
	var giant := Fixture.authored_upgrade("GIANT")
	var enlarged := TowerConfiguration.resolve(blizzard, {}, [giant, chilling]).behaviors[0]
	var normal := TowerConfiguration.resolve(blizzard, {}).behaviors[0]
	_check(enlarged.parameters.reach > normal.parameters.reach and enlarged.behavior.effects.count("slow") == 1
		and enlarged.parameters_for("slow").duration >= normal.parameters.duration,
		"GIANT widens an aura and repeated slow merges without weakening it")

func _stationary_enemy(path: PackedVector2Array, offset: float) -> CombatRuntime.Enemy:
	return Fixture.stationary_enemy(path, offset)

func _combat_fixture(path: PackedVector2Array) -> CombatRuntime:
	var combat := CombatRuntime.new()
	combat.setup([path], 7, DefaultLevel.waves(), 20)
	combat.start_wave()
	return combat

func _test_status_interactions() -> void:
	var path := _straight_path(15)
	var combat := _combat_fixture(path)
	var impact := TowerInstance.new(Vector2i.ZERO, Fixture.attack_definition({"damage": 10.0}))
	var frozen := _stationary_enemy(path, 0.5)
	var normal := _stationary_enemy(path, 1.0)
	frozen.status.freeze = 1.0
	combat.enemies.assign([frozen, normal])
	combat.step(FIXED_STEP, [impact])
	impact.cooldowns[0] = 0.0
	impact.cell = Vector2i(1, 0)
	combat.step(FIXED_STEP, [impact])
	_check(frozen.hp < normal.hp and normal.hp < 100.0, "freeze amplifies a later physical impact")
	var oiled := _stationary_enemy(path, 1.5)
	var burning := _stationary_enemy(path, 1.75)
	oiled.status.oil = 1.0
	for enemy in [oiled, burning]:
		enemy.status.apply_burn(1.0, 4.0, impact)
		combat.enemies.append(enemy)
	combat.step(FIXED_STEP, [])
	_check(oiled.hp < burning.hp and burning.hp < 100.0, "oil amplifies an otherwise equal burn tick")

func _test_anchors_and_rewind() -> void:
	var path := _straight_path(8)
	var combat := _combat_fixture(path)
	var rooted := _stationary_enemy(path, 3.0)
	var stunned := _stationary_enemy(path, 3.0)
	rooted.status.root = 1.0
	stunned.status.stun = 1.0
	combat.enemies.assign([rooted, stunned])
	for effect in ["pull", "knockback"]:
		var tower := TowerInstance.new(Vector2i.ZERO, Fixture.attack_definition(
			{"delivery": "aura", "effects": [effect], "range": 4.0}))
		var before := stunned.progress
		combat.step(FIXED_STEP, [tower])
		_check(is_equal_approx(rooted.progress, 3.0) and stunned.progress < before,
			"root anchors against %s while a stunned enemy can be displaced" % effect)
	rooted.speed = 0.62
	stunned.speed = 2.0
	var before := stunned.progress
	var rewind := TowerInstance.new(Vector2i.ZERO, Fixture.attack_definition(
		{"delivery": "aura", "effects": ["rewind"], "range": 4.0}))
	combat.step(FIXED_STEP, [rewind])
	_check(is_equal_approx(rooted.progress, 3.0 - rooted.speed * EffectResolution.REWIND_SECONDS),
		"rewind ignores the root anchor and uses the enemy's normal speed")
	_check(is_zero_approx(stunned.progress) and before < stunned.speed * EffectResolution.REWIND_SECONDS,
		"rewind moves a faster enemy farther and clamps at the entrance")

func _test_feedback() -> void:
	var path := _straight_path(12)
	var combat := _combat_fixture(path)
	var feedback := preload("res://src/combat_feedback.gd").new()
	feedback.bind(combat)
	var tower := TowerInstance.new(Vector2i.ZERO, Fixture.attack_definition({
		"delivery": "swarm", "damage": 10.0, "critical": 1.0, "range": 4.0}))
	for i in 3:
		Fixture.spawn_enemy(combat, path, 0.5 + i * 0.5).armor = 2
	var first := combat.enemies[0]
	combat.step(FIXED_STEP, [tower])
	_check(feedback.shots.size() == 3 and feedback.shots[2].attack.sequence == 2
		and feedback.flashes.has(tower.cell), "One launch and three staggered swarm paths")
	_check(feedback.hits.has(first) and feedback.hits[first].critical
		and is_equal_approx(feedback.hits[first].fraction, 0.16), "Critical impact after armor")
	combat.damage_enemy(first, 500, tower)
	_check(feedback.hits[first].dead and is_equal_approx(feedback.hits[first].fraction, 1),
		"Overkill is capped at remaining health")
	combat.attacks.clear()
	feedback.advance(0.1)
	_check(not feedback.shots.is_empty(), "Last volley outlives combat cleanup")
	feedback.advance(0.4)
	_check(feedback.shots.is_empty() and feedback.hits.is_empty() and feedback.flashes.is_empty(),
		"Feedback expires without simulation steps")
	for i in 150:
		combat.add_visual(Vector2.ZERO, Vector2.ONE, "beam", "physical")
	_check(feedback.shots.size() == feedback.LIMIT, "Dense volleys stay bounded")
