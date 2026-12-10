extends SceneTree

const CombatRuntime = preload("../src/combat.gd")
const SemanticCatalog = preload("../src/semantic_catalog.gd")
var failures: Array[String] = []

func _initialize() -> void:
	_test_stats()
	_test_wave_lifecycle()
	_test_status_and_loss()
	_test_composable_tower_effects()
	_test_spread_and_attribution()
	_test_upgrade_resolution()
	_test_upgrade_combat()
	_test_added_statuses()
	_test_ten_wave_victory()
	if failures.is_empty():
		print("combat_test: all checks passed")
		quit(0)
	else:
		for failure in failures:
			push_error(failure)
		quit(1)

func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)

func _test_stats() -> void:
	var result := TowerConfiguration.resolve(SemanticCatalog.from_catalog(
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

func _test_wave_lifecycle() -> void:
	var combat := CombatRuntime.new()
	combat.setup([_straight_path(100)], 44)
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
	combat.setup([PackedVector2Array([Vector2(0, 0), Vector2(1, 0)])], 7)
	combat.core = 1
	combat.start_wave()
	for _i in range(100):
		combat.step(0.5, [])
	_check(combat.core < 20, "leaks should reduce core health")
	_check(combat.outcome == "lost", "zero core health should end combat as a loss")

func _test_composable_tower_effects() -> void:
	var combat := CombatRuntime.new()
	combat.setup([_straight_path(100)], 8)
	combat.start_wave()
	var tower := TowerInstance.new(Vector2i.ZERO, SemanticCatalog.from_catalog(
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
	_check(SemanticCatalog._compatible(["poison"], "projectile", "spread"), "poison can spread")
	_check(not SemanticCatalog._compatible(["physical"], "aura", "pierce"), "aura cannot pierce")
	_check(not SemanticCatalog._compatible(["burn"], "projectile", "critical"), "critical needs physical damage")
	var stronger := TowerConfiguration.resolve(SemanticCatalog.from_catalog({"score": 12}), {})
	var weaker := TowerConfiguration.resolve(SemanticCatalog.from_catalog({"score": 6}), {})
	_check(stronger.behaviors[0].parameters.damage > weaker.behaviors[0].parameters.damage, "score increases available power")

func _test_ten_wave_victory() -> void:
	var combat := CombatRuntime.new()
	combat.setup([_straight_path(50)], 99)
	var towers: Array[TowerInstance] = [TowerInstance.new(Vector2i.ZERO, SemanticCatalog.from_catalog(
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
	combat.setup([path], 8)
	combat.start_wave()
	var definition := SemanticCatalog.from_catalog({"effects": ["poison"], "modifier": "spread", "interval": 0.12})
	var second := SemanticCatalog.from_catalog({"effects": ["slow"], "interval": 2.0})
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
	var fire := SemanticCatalog.from_catalog({"word": "FIRE", "score": 7, "effects": ["burn", "physical"]})
	var rapid := UpgradeDefinition.for_word("RAPID", 8)
	var chilling := UpgradeDefinition.for_word("CHILLING", 14)
	var venomous := UpgradeDefinition.for_word("VENOMOUS", 13)
	var bonuses := {"damage": 0.12, "duration": 0.12}
	var base := TowerConfiguration.resolve(fire, bonuses).behaviors[0]
	var upgraded := TowerConfiguration.resolve(fire, bonuses, [venomous, rapid, chilling]).behaviors[0]
	var reordered := TowerConfiguration.resolve(fire, bonuses, [chilling, venomous, rapid]).behaviors[0]
	_check(upgraded.behavior.effects == ["burn", "physical", "slow", "poison"] and fire.behaviors[0].effects == ["burn", "physical"],
		"status upgrades add ordered effects without mutating the base")
	_check(upgraded.behavior.effects == reordered.behavior.effects and upgraded.parameters.damage == reordered.parameters.damage
		and upgraded.parameters.interval == reordered.parameters.interval
		and upgraded.parameters_for("poison").duration == reordered.parameters_for("poison").duration,
		"upgrade permutations yield identical mechanics and numerical parameters")
	_check(is_equal_approx(upgraded.parameters.damage, base.parameters.damage * (1.0 + rapid.power_bonus + chilling.power_bonus + venomous.power_bonus)),
		"additive upgrade power multiplies the enchanted damage")
	_check(upgraded.parameters.interval < base.parameters.interval and upgraded.parameters_for("slow").duration > 0.0,
		"RAPID and CHILLING change cadence and provide a slow")
	var ordinary := TowerConfiguration.resolve(fire, bonuses, [UpgradeDefinition.for_word("CAT", 5)]).behaviors[0]
	var stronger := TowerConfiguration.resolve(fire, bonuses, [UpgradeDefinition.for_word("QUIZ", 22)]).behaviors[0]
	_check(base.parameters.damage < ordinary.parameters.damage and ordinary.parameters.damage < stronger.parameters.damage,
		"generic upgrades boost power with Scrabble score")
	var blizzard := SemanticCatalog.from_catalog({"delivery": "aura", "effects": ["slow", "physical"]})
	var giant := UpgradeDefinition.for_word("GIANT", 6)
	var enlarged := TowerConfiguration.resolve(blizzard, {}, [giant, chilling]).behaviors[0]
	var normal := TowerConfiguration.resolve(blizzard, {}).behaviors[0]
	_check(enlarged.parameters.reach > normal.parameters.reach and enlarged.behavior.effects.count("slow") == 1
		and enlarged.parameters_for("slow").duration >= normal.parameters.duration,
		"GIANT widens an aura and repeated slow merges without weakening it")

func _test_upgrade_combat() -> void:
	var combat := CombatRuntime.new()
	var path := _straight_path(12)
	combat.setup([path], 7)
	combat.start_wave()
	var definition := SemanticCatalog.from_catalog({"effects": ["poison"], "modifier": "spread"})
	var tower := TowerInstance.new(Vector2i.ZERO, definition)
	var explosive := UpgradeDefinition.for_word("EXPLOSIVE", 21)
	var giant := UpgradeDefinition.for_word("GIANT", 6)
	var venomous := UpgradeDefinition.for_word("VENOMOUS", 13)
	tower.upgrades = [venomous, explosive, giant]
	tower.resolve()
	var without_giant := TowerConfiguration.resolve(definition, {}, [explosive, venomous])
	var resolved := tower.configuration.behaviors[0]
	_check(resolved.secondaries.size() == 2 and resolved.secondaries[1].parameters.radius > without_giant.behaviors[0].secondaries[1].parameters.radius,
		"spread and a GIANT blast coexist as ordered on-hit behaviors")
	for offset: float in [0.5, 2.0, 4.0]:
		combat.enemies.append(_stationary_enemy(path, offset))
	var primary := combat.enemies[0]
	var nearby := combat.enemies[1]
	var distant := combat.enemies[2]
	combat.step(1.0 / 60.0, [tower])
	_check(primary.status.poison_stacks.size() == 1 and nearby.status.poison_stacks.is_empty(),
		"VENOMOUS merges with native poison and Spread still requires pre-hit poison")
	_check(nearby.hp < 100.0 and distant.hp == 100.0 and combat.events.size() == 1,
		"the blast damages nearby enemies without emitting recursive hit events")
	tower.cooldowns[0] = 0.0
	combat.step(1.0 / 60.0, [tower])
	_check(nearby.status.poison_stacks.size() == 1 and primary.status.poison_stacks.size() == 2,
		"the next hit spreads poison alongside the blast, keeping one direct stack per hit")

func _test_added_statuses() -> void:
	var combat := CombatRuntime.new()
	var path := _straight_path(12)
	combat.setup([path], 7)
	combat.start_wave()
	var fire := SemanticCatalog.from_catalog({"word": "FIRE", "score": 7, "effects": ["burn", "physical"]})
	var tower := TowerInstance.new(Vector2i.ZERO, fire)
	tower.upgrades = [UpgradeDefinition.for_word("CHILLING", 14), UpgradeDefinition.for_word("VENOMOUS", 13), null]
	tower.resolve()
	var enemy := _stationary_enemy(path, 1.0)
	combat.enemies.append(enemy)
	combat.step(1.0 / 60.0, [tower])
	_check(enemy.status.burn > 0.0 and enemy.status.slow > 0.0 and enemy.status.poison_stacks.size() == 1,
		"CHILLING and VENOMOUS apply slow and poison alongside FIRE's native burn")
	_check(enemy.hp < 100.0 and combat.events.size() == 1,
		"the composed attack still deals direct damage as a single hit")

func _stationary_enemy(path: PackedVector2Array, offset: float) -> CombatRuntime.Enemy:
	var enemy := CombatRuntime.Enemy.new()
	enemy.route = path
	enemy.progress = offset
	enemy.hp = 100.0
	enemy.speed = 0.0
	enemy.sync_position()
	return enemy
