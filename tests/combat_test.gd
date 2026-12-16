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
	_test_upgrade_combat()
	_test_physical_attachment_on_control()
	_test_self_upgrade()
	_test_equivalent_hit_attachments()
	_test_added_statuses()
	_test_combat_vocabulary()
	_test_status_interactions()
	_test_anchors_and_rewind()
	_test_economy_triggers()
	_test_friendly_support()
	_test_support_configuration_changes()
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

func _test_economy_triggers() -> void:
	var path := _straight_path(30)
	var combat := CombatRuntime.new()
	combat.setup([path], 42, DefaultLevel.waves(), 20)
	var mint := TowerInstance.new(Vector2i(10, 0), Fixture.mechanics_corpus().definition_for("MINT"))
	combat.step(FIXED_STEP, [mint])
	_check(combat.coins_earned == 0, "periodic income waits for combat")
	combat.start_wave()
	combat.step(FIXED_STEP, [mint])
	_check(combat.enemies.is_empty() and combat.coins_earned == 1, "MINT pays without an enemy or delivery")

	var volley := Fixture.attack_definition({"delivery": "swarm", "effects": ["physical"]})
	volley.behaviors.append(GameplayBehavior.generate_coins(GameplayBehavior.Trigger.ON_ATTACK, 1.0))
	var attacker := TowerInstance.new(Vector2i.ZERO, volley)
	combat = _combat_fixture(path)
	for index in 3:
		Fixture.spawn_enemy(combat, path, 0.5 + index * 0.25)
	combat.step(FIXED_STEP, [attacker])
	_check(combat.events.size() == 3 and combat.coins_earned == 1, "an attack pays once for a three-target volley")

	combat = _combat_fixture(path)
	var bounty := TowerInstance.new(Vector2i(10, 0), Fixture.mechanics_corpus().definition_for("BOUNTY"))
	var harvest := TowerInstance.new(Vector2i.ZERO, Fixture.mechanics_corpus().definition_for("HARVEST"))
	var bank := TowerInstance.new(Vector2i(12, 0), Fixture.mechanics_corpus().definition_for("BANK"))
	combat._spawn_remaining = 0
	for index in 2:
		var enemy := _stationary_enemy(path, 0.5 + index * 0.25)
		enemy.hp = 0.1
		enemy.status.apply_poison(1.0, 100.0, bounty)
		combat.enemies.append(enemy)
	var towers: Array[TowerInstance] = [bounty, harvest, bank]
	combat.step(FIXED_STEP, towers)
	_check(combat.coins_earned == 8, "two sourced status kills pay BOUNTY twice, HARVEST once, and BANK once")
	combat.step(FIXED_STEP, towers)
	_check(combat.coins_earned == 8, "cleared step events cannot replay payouts")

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
	var mint := TowerInstance.new(Vector2i(8, 0), Fixture.mechanics_corpus().definition_for("MINT"))
	var rhythm := TowerInstance.new(Vector2i(8, 1), Fixture.mechanics_corpus().definition_for("RHYTHM"))
	combat = _combat_fixture(path)
	TowerConfiguration.refresh_support([mint, rhythm])
	combat.step(FIXED_STEP, [mint, rhythm])
	combat.step(FIXED_STEP, [mint, rhythm])
	_check(mint.cooldowns[0] < 3.0 - FIXED_STEP, "behavior frequency support accelerates targetless production")
	var mint_cooldown := mint.cooldowns[0]
	mint.upgrades[0] = Fixture.authored_upgrade("GOLDEN")
	mint.resolve()
	_check(mint.cooldowns == [mint_cooldown], "attaching a new behavior preserves the active base cooldown")

func _test_support_configuration_changes() -> void:
	var session := Fixture.create_session()
	var recipient := Vector2i(0, 1)
	var source := Vector2i(1, 1)
	_check(Fixture.place(session, "MINT", recipient).is_empty(), "place income tower for support preview")
	_check(Fixture.place(session, "RHYTHM", source).is_empty(), "place periodic support source")
	var mint := session.tower_at(recipient)
	if mint == null or session.tower_at(source) == null:
		return
	var stats := mint.effective_configuration.behaviors[0].parameters
	_check(is_equal_approx(stats.interval, 3.0 / 1.2), "placement immediately updates a recipient's displayed interval")
	Fixture.configure(session, "RAPID")
	var preview := session.preview_upgrade("RAPID", recipient)
	_check(preview != null, "supported income upgrade can be previewed")
	if preview == null:
		return
	_check(session.upgrade("RAPID", recipient).is_empty(), "apply supported income upgrade")
	var preview_interval := preview.behaviors[0].parameters.interval
	_check(is_equal_approx(preview_interval, mint.effective_configuration.behaviors[0].parameters.interval),
		"supported preview matches the installed interval")
	_check(Fixture.upgrade(session, "FIRE", source).is_empty(), "apply a power upgrade to the support source")
	_check(mint.effective_configuration.behaviors[0].parameters.interval < preview_interval,
		"upgrading a support source updates its recipient before combat")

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

func _test_upgrade_combat() -> void:
	var combat := CombatRuntime.new()
	var path := _straight_path(12)
	combat.setup([path], 7, DefaultLevel.waves(), 20)
	combat.start_wave()
	var definition := Fixture.attack_definition({"effects": ["poison"], "modifier": "spread"})
	var tower := TowerInstance.new(Vector2i.ZERO, definition)
	var explosive := Fixture.authored_upgrade("EXPLOSIVE")
	var giant := Fixture.authored_upgrade("GIANT")
	var venomous := Fixture.authored_upgrade("VENOMOUS")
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

func _test_physical_attachment_on_control() -> void:
	var definition := Fixture.attack_definition({"effects": ["slow"], "damage": 10.0})
	var tower := TowerInstance.new(Vector2i.ZERO, definition)
	var before := MechanicPresentation.rows(tower.configuration.behaviors[0])
	var upgrade := UpgradeDefinition.with_power("IMPACT", 12, 0.0)
	upgrade.effect_factors["physical"] = BehaviorParameters.new()
	tower.upgrades[0] = upgrade
	tower.resolve()
	var attack := tower.configuration.behaviors[0]
	var rows := MechanicPresentation.rows(attack)
	if not before.has("control_impact") or not rows.has("physical") or not rows.has("control_impact"):
		_check(false, "physical attachment presents both the direct hit and the retained control impact")
		return
	var physical: float = rows.physical[1][0]
	var control: float = rows.control_impact[1][0]
	_check(rows.control_impact[3] == "Control impact" and control == before.control_impact[1][0],
		"retained impact keeps its damage and has a distinct caption")
	var path := _straight_path(12)
	var combat := _combat_fixture(path)
	var enemy := Fixture.spawn_enemy(combat, path, 1.0)
	enemy.armor = 2.0
	BehaviorExecution.tick(combat, tower, FIXED_STEP, RandomNumberGenerator.new())
	_check(is_equal_approx(100.0 - enemy.hp, (physical - enemy.armor) + (control - enemy.armor))
		and enemy.status.slow > 0.0, "launch applies both displayed impacts with armor on each")

func _test_equivalent_hit_attachments() -> void:
	var combat := CombatRuntime.new()
	var path := _straight_path(12)
	combat.setup([path], 7, DefaultLevel.waves(), 20)
	combat.start_wave()
	var definition := Fixture.attack_definition({"effects": ["physical"]})
	var tower := TowerInstance.new(Vector2i.ZERO, definition)
	var venom := UpgradeDefinition.with_power("VENOM", 10, 0.0)
	var toxic := UpgradeDefinition.with_power("TOXIC", 14, 0.0)
	for upgrade: UpgradeDefinition in [venom, toxic]:
		var attachment := GameplayBehavior.new()
		attachment.trigger = GameplayBehavior.Trigger.ON_HIT
		attachment.targeting = GameplayBehavior.Targeting.HIT_TARGET
		attachment.effects = ["poison"]
		attachment.overrides.intensity = 0.5
		upgrade.added_behaviors.append(attachment)
	tower.upgrades = [venom, toxic, null]
	tower.resolve()
	var attachments := tower.configuration.behaviors[0].secondaries
	_check(attachments.size() == 1 and is_equal_approx(attachments[0].parameters.intensity, tower.configuration.behaviors[0].parameters.intensity),
		"equivalent on-hit specifications combine into one stronger poison application")
	var enemy := Fixture.spawn_enemy(combat, path, 1.0)
	combat.step(FIXED_STEP, [tower])
	_check(enemy.status.poison_stacks.size() == 1, "equivalent hit attachments execute once")

func _test_added_statuses() -> void:
	var combat := CombatRuntime.new()
	var path := _straight_path(12)
	combat.setup([path], 7, DefaultLevel.waves(), 20)
	combat.start_wave()
	var fire := Fixture.attack_definition({"word": "FIRE", "score": 7, "effects": ["burn", "physical"]})
	var tower := TowerInstance.new(Vector2i.ZERO, fire)
	tower.upgrades = [Fixture.authored_upgrade("CHILLING"), Fixture.authored_upgrade("VENOMOUS"), null]
	tower.resolve()
	var enemy := _stationary_enemy(path, 1.0)
	combat.enemies.append(enemy)
	combat.step(1.0 / 60.0, [tower])
	_check(enemy.status.burn > 0.0 and enemy.status.slow > 0.0 and enemy.status.poison_stacks.size() == 1,
		"CHILLING and VENOMOUS apply slow and poison alongside FIRE's native burn")
	_check(enemy.hp < 100.0 and combat.events.size() == 1,
		"the composed attack still deals direct damage as a single hit")

func _stationary_enemy(path: PackedVector2Array, offset: float) -> CombatRuntime.Enemy:
	return Fixture.stationary_enemy(path, offset)

func _build_fixture(session: GameSession, cell: Vector2i, base: String, upgrades: Array[String]) -> TowerInstance:
	var placement := Fixture.place(session, base, cell)
	_check(placement.is_empty(), "%s placement failed: %s" % [base, placement])
	if not placement.is_empty():
		return null
	for word in upgrades:
		var installation := Fixture.upgrade(session, word, cell)
		_check(installation.is_empty(), "%s upgrade on %s failed: %s" % [word, base, installation])
	return session.tower_at(cell)

func _fixture_path(tower: TowerInstance, offset: Vector2 = Vector2.ZERO) -> PackedVector2Array:
	var path := _straight_path(15)
	for index in path.size():
		path[index] += Vector2(tower.cell) + Vector2(-3.0, 0.0) + offset
	return path

func _combat_fixture(path: PackedVector2Array) -> CombatRuntime:
	var combat := CombatRuntime.new()
	combat.setup([path], 7, DefaultLevel.waves(), 20)
	combat.start_wave()
	return combat

func _test_combat_vocabulary() -> void:
	var session := GameSession.new(Fixture.legacy_level(), Fixture.mechanics_corpus())
	session.coins = 3
	var volcano := _build_fixture(session, Vector2i(0, 1), "VOLCANO", ["MAGNETIC"])
	var fart := _build_fixture(session, Vector2i(1, 1), "FART", ["CONTAGIOUS"])
	var arrow := _build_fixture(session, Vector2i(2, 1), "ARROW", ["PIERCING", "ELECTRIC"])
	var fire := _build_fixture(session, Vector2i(3, 1), "FIRE", ["CHILLING", "EXPLOSIVE", "WARP"])
	var swarm := _build_fixture(session, Vector2i(4, 1), "SWARM", ["VENOMOUS"])
	var storm := _build_fixture(session, Vector2i(5, 1), "STORM", [])
	var bomb := _build_fixture(session, Vector2i(6, 1), "BOMB", [])
	if volcano == null or fart == null or arrow == null or fire == null or swarm == null or storm == null or bomb == null:
		return
	_test_magnetic_field(volcano)
	_test_contagion(fart)
	_test_piercing_conduction(arrow)
	_test_warp_blast(fire)
	_test_venomous_swarm(swarm)
	_test_chain(storm)
	_test_death_blast(bomb)

func _test_magnetic_field(tower: TowerInstance) -> void:
	var path := _fixture_path(tower)
	var combat := _combat_fixture(path)
	var center := _stationary_enemy(path, 3.0)
	var ahead := _stationary_enemy(path, 4.0)
	var behind := _stationary_enemy(path, 2.0)
	combat.report.towers[tower] = Combat.Contribution.new()
	combat.enemies.assign([center, ahead, behind])
	combat.step(FIXED_STEP, [tower])
	_check(combat.fields.size() == 1 and center.status.burn > 0.0,
		"VOLCANO leaves a persistent damaging field after its first pulse")
	_check(ahead.progress < 4.0 and behind.progress > 2.0,
		"MAGNETIC pulls enemies on both sides toward the field center")
	var after_first_pulse := center.hp
	for _tick in 30:
		combat.step(FIXED_STEP, [])
	_check(center.hp < after_first_pulse - center.status.burn_damage * 0.5 and combat.fields.size() == 1,
		"the established field persists and damages without another tower attack")
	for _tick in 60:
		combat.step(FIXED_STEP, [])
	_check(is_equal_approx(combat.report.towers[tower].damage, 300.0 - (center.hp + ahead.hp + behind.hp)),
		"Effective damage includes collateral and status effects")
	_check(combat.fields.is_empty(), "a field expires after its limited pulses")

func _test_contagion(tower: TowerInstance) -> void:
	var path := _fixture_path(tower)
	var combat := _combat_fixture(path)
	var range_limit := tower.configuration.behaviors[0].parameters.reach
	var carrier := _stationary_enemy(path, 3.0 + range_limit - 0.1)
	var neighbor := _stationary_enemy(path, 3.0 + range_limit + 0.4)
	combat.report.towers[tower] = Combat.Contribution.new()
	combat.enemies.assign([carrier, neighbor])
	combat.step(FIXED_STEP, [tower])
	_check(carrier.status.poison > 0.0 and carrier.status.contagion > 0.0,
		"CONTAGIOUS FART creates a poisoned carrier")
	for _tick in 50:
		combat.step(FIXED_STEP, [])
		if neighbor.status.poison > 0.0:
			break
	_check(is_equal_approx(combat.report.towers[tower].damage, 200.0 - (carrier.hp + neighbor.hp)),
		"Effective damage includes collateral and status effects")
	_check(neighbor.status.poison > 0.0 and neighbor.status.contagion == 0.0,
		"contagion reaches outside the original aura and does not copy its transmission marker")
	if not neighbor.status.poison_stacks.is_empty():
		_check(neighbor.status.poison_stacks[0].source == tower,
			"transmitted poison retains tower attribution")

func _test_piercing_conduction(tower: TowerInstance) -> void:
	var path := _fixture_path(tower)
	var side := _fixture_path(tower, Vector2(0.0, 0.75))
	var combat := _combat_fixture(path)
	var primary := _stationary_enemy(path, 4.0)
	var pierced := _stationary_enemy(path, 5.0)
	var conducted := _stationary_enemy(side, 4.0)
	primary.status.wet = 2.0
	conducted.status.wet = 2.0
	combat.enemies.assign([primary, pierced, conducted])
	combat.step(FIXED_STEP, [tower])
	_check(primary.hp < 100.0 and pierced.hp < 100.0 and conducted.hp < 100.0,
		"PIERCING ELECTRIC ARROW hits inline enemies and conducts off the projectile line")
	_check(combat.events.size() == 2 and combat.events[0].target == primary and combat.events[1].target == pierced,
		"conducted damage emits no extra direct-hit event")

func _test_warp_blast(tower: TowerInstance) -> void:
	var path := _fixture_path(tower)
	var combat := _combat_fixture(path)
	var primary := _stationary_enemy(path, 5.0)
	primary.speed = 1.3
	var nearby := _stationary_enemy(path, 6.15)
	combat.report.towers[tower] = Combat.Contribution.new()
	combat.enemies.assign([primary, nearby])
	combat.step(FIXED_STEP, [tower])
	_check(is_equal_approx(combat.report.towers[tower].damage, 200.0 - (primary.hp + nearby.hp)),
		"Effective damage includes collateral and status effects")
	_check(primary.progress < 5.0 and primary.status.burn > 0.0 and primary.status.chill > 0.0,
		"CHILLING EXPLOSIVE WARP FIRE rewinds, burns and chills its projectile target")
	_check(nearby.hp < 100.0 and nearby.status.chill == 0.0 and combat.events.size() == 1,
		"EXPLOSIVE splashes the original impact point without copying the projectile payload")
	tower.cooldowns[0] = 0.0
	combat.step(FIXED_STEP, [tower])
	_check(primary.status.freeze > 0.0, "two chilling hits freeze the same target")

func _test_venomous_swarm(tower: TowerInstance) -> void:
	var path := _fixture_path(tower)
	var combat := _combat_fixture(path)
	for progress: float in [5.0, 4.5, 4.0, 3.5]:
		combat.enemies.append(_stationary_enemy(path, progress))
	combat.step(FIXED_STEP, [tower])
	_check(combat.events.size() == 3 and combat.enemies[0].status.poison == 0.0,
		"SWARM chooses at most three nearest distinct targets")
	for index in range(1, 4):
		_check(combat.enemies[index].status.poison_stacks.size() == 1 and combat.enemies[index].hp < 100.0,
			"VENOMOUS adds a poison application to each swarm hit")

func _test_chain(tower: TowerInstance) -> void:
	var path := _fixture_path(tower)
	var combat := _combat_fixture(path)
	var spacing := tower.configuration.behaviors[0].parameters.radius * 0.8
	for index in 4:
		combat.enemies.append(_stationary_enemy(path, 3.5 + index * spacing))
	combat.step(FIXED_STEP, [tower])
	_check(combat.events.size() == 3 and combat.enemies[3].hp == 100.0,
		"STORM chains to two additional targets and stops before an otherwise reachable fourth")
	for index in 3:
		_check(combat.enemies[index].hp < 100.0, "each selected target in the chain takes damage")

func _test_death_blast(tower: TowerInstance) -> void:
	var path := _fixture_path(tower)
	var combat := _combat_fixture(path)
	var first := _stationary_enemy(path, 3.2)
	var collateral := _stationary_enemy(path, 4.1)
	var survivor := _stationary_enemy(path, 4.9)
	combat.enemies.assign([first, collateral, survivor])
	combat.step(FIXED_STEP, [tower])
	_check(first.status.volatile_time > 0.0 and collateral.status.volatile_time > 0.0,
		"BOMB can prime two enemies with the same pulse")
	first.hp = 0.1
	collateral.hp = 0.1
	var finisher := TowerInstance.new(tower.cell, Fixture.attack_definition({"damage": 2.0}))
	combat.report.towers[tower] = Combat.Contribution.new()
	combat.report.towers[finisher] = Combat.Contribution.new()
	combat.step(FIXED_STEP, [finisher])
	_check(combat.report.towers[tower].kills == 1 and combat.report.towers[finisher].kills == 1,
		"Credit secondary blast and direct kills separately")
	var kills := combat.events.filter(func(event: GameplayEvent) -> bool: return event.kind == GameplayEvent.Kind.KILL)
	_check(kills.size() == 2 and kills[0].target == first and kills[0].source == finisher
		and kills[1].target == collateral and kills[1].source == tower,
		"death records credit the finishing hit and the original volatile mark separately")
	_check(combat.enemies == [survivor] and survivor.hp == 100.0,
		"a collateral death cannot detonate its own volatile mark")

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

func _test_self_upgrade() -> void:
	var run := GameSession.new(Fixture.legacy_level())
	var cell := Vector2i(1, 0)
	_check(Fixture.place(run, "AIR", cell).is_empty(), "place production AIR")
	var tower := run.tower_at(cell)
	var base := tower.configuration.behaviors[0].parameters
	tower.cooldowns[0] = 0.25
	_check(Fixture.upgrade(run, "AIR", cell).is_empty(), "install AIR on AIR")
	var restored := GameSession.from_build_snapshot(run.build_snapshot(), run.corpus)
	_check(restored != null, "AIR checkpoint restores")
	if restored == null:
		return
	tower = restored.tower_at(cell)
	_check(tower.configuration.behaviors.size() == 1 and tower.cooldowns == [0.25],
		"reinforced AIR preserves the base cooldown")
	var stats := tower.configuration.behaviors[0].parameters
	_check(stats.damage > base.damage and stats.interval == base.interval,
		"AIR adds damage at the original cadence")

	var enemy := Fixture.spawn_enemy(restored.combat, PackedVector2Array([cell, cell + Vector2i.RIGHT]), 0.5)
	tower.cooldowns[0] = 0.0
	BehaviorExecution.tick(restored.combat, tower, FIXED_STEP, restored.rng)
	_check(is_equal_approx(enemy.hp, 100.0 - stats.damage), "combat deals the single stacked aura hit")

	for word: String in ["MINT", "COACH"]:
		var utility_cell := cell + Vector2i.RIGHT * (1 if word == "MINT" else 3)
		_check(Fixture.place(restored, word, utility_cell).is_empty(), "place " + word)
		var utility := restored.tower_at(utility_cell)
		Fixture.configure(restored, word)
		var preview := restored.preview_upgrade(word, utility_cell)
		_check(preview != null and utility != null
			and preview.behaviors.size() == utility.configuration.behaviors.size(), word + " previews one utility")
		if utility == null or preview == null:
			continue
		var before := utility.configuration.behaviors.back().parameters as BehaviorParameters
		_check(restored.upgrade(word, utility_cell).is_empty(), "install " + word)
		var after := utility.configuration.behaviors.back().parameters as BehaviorParameters
		_check(preview.behaviors.size() == utility.configuration.behaviors.size()
			and is_equal_approx(preview.behaviors.back().parameters.intensity, after.intensity)
			and is_equal_approx(preview.behaviors.back().parameters.coin_amount, after.coin_amount)
			and (after.intensity > before.intensity or after.coin_amount > before.coin_amount),
			word + " strengthens the installed utility by the previewed amount")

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
