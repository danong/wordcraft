extends SceneTree

const CombatRuntime = preload("../src/combat.gd")
var failures: Array[String] = []

func _initialize() -> void:
	_test_stats()
	_test_wave_lifecycle()
	_test_status_and_loss()
	_test_composable_tower_effects()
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
	var result: Dictionary = CombatRuntime.stats(
		{"damage": 10.0, "interval": 2.0, "range": 4.0, "duration": 3.0, "critical": 0.1},
		{"damage": 0.25, "range": 0.5, "duration": 1.0, "critical": 0.2}
	)
	_check(is_equal_approx(result.damage, 12.5), "damage bonus should be additive percentage")
	_check(is_equal_approx(result.range, 6.0), "range bonus should be additive percentage")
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
	var tower := {
		"cell": Vector2i(0, 0),
		"definition": {"score": 8, "effects": ["poison", "burn"], "delivery": "aura", "interval": 0.12},
		"bonuses": {},
		"cooldown": 0.0,
	}
	var towers: Array[Dictionary] = [tower]
	for tick: int in range(72):
		combat.step(1.0 / 60.0, towers)
	_check(not combat.enemies.is_empty(), "aura target should spawn and survive initial damage")
	if not combat.enemies.is_empty():
		var target := combat.enemies[0]
		var was_damaged := target.hp < target.max_hp
		target.hp = 100.0
		_check(target.poison_stacks.size() > 1, "poison should stack")
		_check(target.burn > 0.0 and was_damaged, "burn should apply and damage the target")
		towers.clear()
		for tick: int in range(190):
			combat.step(1.0 / 60.0, towers)
		_check(target.poison_stacks.is_empty() and target.burn == 0.0, "statuses should expire")
	_check(CombatRuntime.compatible(["poison"], "projectile", "spread"), "poison can spread")
	_check(not CombatRuntime.compatible(["physical"], "aura", "pierce"), "aura cannot pierce")
	_check(not CombatRuntime.compatible(["burn"], "projectile", "critical"), "critical needs physical damage")
	_check(CombatRuntime.stats({"score": 12}, {}).damage > CombatRuntime.stats({"score": 6}, {}).damage, "score increases available power")

func _test_ten_wave_victory() -> void:
	var combat := CombatRuntime.new()
	combat.setup([_straight_path(50)], 99)
	var towers: Array[Dictionary] = [{
		"cell": Vector2i(0, 0),
		"definition": {"score": 1000, "effects": ["physical"], "delivery": "projectile", "range": 10.0, "interval": 0.12},
		"bonuses": {},
		"cooldown": 0.0,
	}]
	for _i in range(1000):
		if not combat.active and combat.outcome.is_empty() and combat.wave < 10:
			combat.start_wave()
		combat.step(0.5, towers)
		if not combat.outcome.is_empty():
			break
	_check(combat.wave == 10, "combat should schedule ten progressively harder waves")
	_check(combat.outcome == "won", "clearing wave ten should win")
