extends SceneTree

const Fixture := preload("res://tests/game_fixture.gd")
const DefaultLevel := preload("res://src/default_level.gd")
const TILE := LevelDefinition.Terrain

var failures := 0

func _initialize() -> void:
	_check_lane_projection()
	_check_tile_parameters()
	_check_status_execution()
	_check_prospective_resolution()
	quit(1 if failures > 0 else 0)

func _check_lane_projection() -> void:
	const Lanes := preload("res://src/presentation/lanes.gd")
	const Board := preload("res://src/board_view.gd")
	var board := Board.new()
	var level := Fixture.alternate_level()
	board.fit(level.size, Vector2(800, 600))
	var pitch := board.cell_center(Vector2.ONE) - board.cell_center(Vector2.ZERO)
	_check(is_equal_approx(pitch.y, pitch.x * 0.8), "Fit projects the page without rotation")
	for y in level.size.y:
		for x in level.size.x:
			var center := board.cell_center(Vector2(x, y))
			_check(board.cell_at(center) == Vector2i(x, y), "Tilt preserves cell picking")
	board.free()
	var path := PackedVector2Array([Vector2.ZERO, Vector2.RIGHT, Vector2.ONE, Vector2(2, 1)])
	for step in [0.5, 1.5, 2.5]:
		var a := Lanes.pose(path, step - 0.0001)
		var b := Lanes.pose(path, step + 0.0001)
		_check(a.origin.distance_to(b.origin) < 0.001 and a.x.dot(b.x) > 0.999,
			"Adjacent turns meet at a common position and tangent")
	var bend := Lanes.pose(path, 1.0)
	_check(is_equal_approx(bend.origin.distance_to(Vector2(0.5, 0.5)), 0.5)
		and bend.x.is_equal_approx(Vector2.ONE.normalized()), "The nose follows the lane arc")

func _check_tile_parameters() -> void:
	var definition := Fixture.attack_definition({
		"range": 3.0, "radius": 1.4, "interval": 0.19, "damage": 5.0,
		"duration": 4.0, "delivery": "pulse",
		"effects": ["physical", "lightning", "burn", "bleed", "poison", "oil", "volatile", "knockback"],
	})
	definition.behaviors.append(GameplayBehavior.generate_coins(GameplayBehavior.Trigger.PERIODIC, 2.0, 1.0))
	var support := GameplayBehavior.support("damage_boost", 2.5, 0.25)
	support.effects.append("range_boost")
	definition.behaviors.append(support)
	var ordinary := TowerConfiguration.resolve(definition, {}).behaviors
	for tile in LevelDefinition.ENHANCEMENTS:
		var configuration := TowerConfiguration.resolve(definition, {}, [], tile)
		var attack := configuration.behaviors[0]
		var damage_multiplier := 2.0 if tile == TILE.DMG else 1.0
		_close(attack.parameters.damage, ordinary[0].parameters.damage * damage_multiplier, "Physical impact")
		_close(attack.parameters_for("lightning").damage, ordinary[0].parameters.damage * damage_multiplier, "Lightning impact")
		_close(attack.parameters.damage * attack.displacement_damage_scale, ordinary[0].parameters.damage, "Knockback input")
		_close(attack.parameters.reach, ordinary[0].parameters.reach * (2.0 if tile == TILE.RNG else 1.0), "Attack reach")
		_close(attack.parameters.radius, ordinary[0].parameters.radius, "Attack radius")
		_close(attack.parameters.interval, TowerConfiguration.MIN_INTERVAL if tile == TILE.SPD else ordinary[0].parameters.interval, "Capped attack interval")
		for effect in ["poison", "burn", "bleed", "volatile", "oil"]:
			var factor := 2.0 if (tile == TILE.DMG and effect != "oil") or (tile == TILE.PSN and effect == "poison") or (tile == TILE.BURN and effect == "burn") else 1.0
			_close(attack.parameters_for(effect).intensity, ordinary[0].parameters.intensity * factor, effect + " intensity")
			_close(attack.parameters_for(effect).duration, ordinary[0].parameters.duration, effect + " duration")
		var income := configuration.behaviors[1]
		_close(income.parameters_for("coins").coin_amount, 4.0 if tile == TILE.GOLD else 2.0, "Coin payout")
		_close(income.parameters.interval, 1.0, "Income interval")
		_close(configuration.behaviors[2].parameters.radius, 2.5, "Support radius")
		_close(configuration.behaviors[2].parameters.intensity, 0.25, "Support strength")
		_check(configuration.terrain_applied, "Every tile affects its compatible behavior")
		var passive := TowerDefinition.new()
		passive.entry = definition.entry
		passive.behaviors = [support]
		_check(not TowerConfiguration.resolve(passive, {}, [], tile).terrain_applied, "Support-only towers receive no terrain benefit")
	_close(definition.behaviors[0].overrides.damage, 5.0, "Repeated resolution leaves catalog parameters intact")
	var venom := Fixture.authored_upgrade("VENOMOUS")
	var projectile := Fixture.attack_definition({})
	var installed: Array[UpgradeDefinition] = [venom, Fixture.authored_upgrade("GOLDEN")]
	var base := TowerConfiguration.resolve(projectile, {}, installed)
	var poisoned := TowerConfiguration.resolve(projectile, {}, installed, TILE.PSN)
	var golden := TowerConfiguration.resolve(projectile, {}, installed, TILE.GOLD)
	_close(poisoned.behaviors[0].parameters_for("poison").intensity,
		base.behaviors[0].parameters_for("poison").intensity * 2, "Poison terrain doubles upgrade-added poison")
	_close(golden.behaviors[1].parameters_for("coins").coin_amount,
		base.behaviors[1].parameters_for("coins").coin_amount * 2, "Gold terrain doubles upgrade-added income")
	var spread := Fixture.attack_definition({"effects": ["poison"], "modifier": "spread"})
	var ordinary_spread := TowerConfiguration.resolve(spread, {}).behaviors[0]
	var enhanced_spread := TowerConfiguration.resolve(spread, {}, [], TILE.PSN).behaviors[0]
	_close(enhanced_spread.secondaries[0].parameters_for("poison").intensity,
		ordinary_spread.secondaries[0].parameters_for("poison").intensity * 2, "Spread rate scales once")
	var fast := Fixture.attack_definition({"interval": 0.5})
	var tempo := TowerConfiguration.resolve(fast, {}, [], TILE.SPD)
	_close(tempo.behaviors[0].parameters.interval, 0.25, "Speed doubles uncapped frequency")
	var amplified := tempo.with_support({"behavior_rate": 0.5, "attack_rate": 0.5})
	_close(amplified.behaviors[0].parameters.interval, 0.125, "Speed multiplies incoming tempo")
	var capped := tempo.with_support({"behavior_rate": 2.0})
	_close(capped.behaviors[0].parameters.interval, TowerConfiguration.MIN_INTERVAL, "Support respects the enhanced speed cap")
	var rows := MechanicPresentation.rows(ordinary[2])
	_check(rows.has("damage_boost") and rows.has("range_boost") and rows.size() == 3,
		"Both support effects retain their own comparison rows")
	rows = MechanicPresentation.rows(ordinary[0])
	_check(rows.has("physical") and rows.has("lightning") and rows.has("burn") and rows.has("poison"),
		"Attack effects have distinct comparison identifiers")

func _check_status_execution() -> void:
	var defense := Fixture.attack_definition({"effects": ["poison", "burn", "stun", "root", "oil"], "duration": 8.0})
	var tower := TowerInstance.new(Vector2i.ZERO, defense, TILE.DMG)
	var attack := tower.configuration.behaviors[0]
	var session := Fixture.create_session()
	var path := session.level.route_at(0)
	var enemy := Fixture.spawn_enemy(session.combat, path, 1.0)
	for hit in EnemyStatus.POISON_LIMIT + 2:
		EffectResolution.apply(session.combat, enemy, attack, attack.parameters.damage, tower)
	_check(enemy.status.poison_stacks.size() == EnemyStatus.POISON_LIMIT, "Enhanced damage preserves the poison stack cap")
	_close(enemy.status.poison_stacks[0].timing.y, attack.parameters_for("poison").intensity, "Applied poison rate")
	_close(enemy.status.burn_damage, attack.parameters_for("burn").intensity * EffectResolution.BURN_RATE_FACTOR, "Strongest burn rate, without stacking")
	_close(enemy.status.stun, EffectResolution.stun_duration(8.0), "Stun cap")
	_close(enemy.status.root, EffectResolution.ROOT_DURATION_LIMIT, "Root cap")

	var dt := 1.0 / 60.0
	var expected := EnemyStatus.POISON_LIMIT * attack.parameters_for("poison").intensity \
		+ enemy.status.burn_damage * (1.0 + EnemyStatus.POISON_BURN_BONUS) * (1.0 + EnemyStatus.OIL_BURN_BONUS)
	_close(enemy.status.tick_damage(dt).amount, expected * dt, "Poison and oil still amplify enhanced burn once")

func _check_prospective_resolution() -> void:
	var level := LevelDefinition.create(Vector2i(8, 6),
		[[Vector2i(0, 5), Vector2i(7, 5)]], DefaultLevel.waves(), 20, "FIRESTONE", 42,
		{Vector2i(3, 0): TILE.DMG},
		-1, -1, "", CampaignBalance.parse("tiers-v8"))
	var session := GameSession.new(level, Fixture.local_corpus(Fixture.WORDS + ["EXPLOSIVE", "VENOMOUS", "GOLDEN"]))
	var cell := Vector2i(3, 0)
	_check(Fixture.place(session, "AIM", Vector2i(1, 0)).is_empty(), "Place A")
	_check(Fixture.place(session, "RAT", Vector2i(2, 0)).is_empty(), "Place R")
	_check(Fixture.place(session, "COACH", Vector2i(2, 1)).is_empty(), "Place damage support")
	var rat := session.tower_at(Vector2i(2, 0))
	rat.cooldowns[0] = 0.5
	var rat_config := rat.effective_configuration
	Fixture.configure(session, "TEAR")
	var random_state := session.rng.state
	var preview := session.preview_placement("tea", cell)
	_check(preview.words.size() == 1 and preview.words[0]["text"] == "ART", "Preview finds the new board word")
	_close(preview.support["damage_boost"], 0.2, "Preview incoming support")
	var preview_damage := preview.configuration.behaviors[0].parameters.damage
	var base_damage := TowerConfiguration.resolve(session.definition_for("TEA"), {}).behaviors[0].parameters.damage
	_close(preview_damage, base_damage * 2.0 * (1.0 + session.corpus.upgrade_for("ART").power_bonus * 0.25) * 1.2, "Terrain, board word and support multiply")
	_check(session.rng.state == random_state and session.rack == "TEAR" and session.tower_at(cell) == null
		and session.board_words.is_empty() and rat.effective_configuration == rat_config
		and rat.cooldowns[0] == 0.5, "Placement preview leaves run and cooldown state intact")
	_check(session.place("TEA", cell).is_empty(), "Install placement")
	var tower := session.tower_at(cell)
	_close(tower.effective_configuration.behaviors[0].parameters.damage, preview_damage, "Installed placement matches preview")
	_close(rat.cooldowns[0], 0.5, "Placement preserves retained cooldowns")

	Fixture.configure(session, "EXPLOSIVE")
	random_state = session.rng.state
	var before := tower.effective_configuration
	var upgrade := session.preview_upgrade("EXPLOSIVE", cell)
	var prospective := upgrade.behaviors[0]
	_check(session.rack == "EXPLOSIVE" and session.rng.state == random_state
		and tower.effective_configuration == before and tower.upgrades.count(null) == 3, "Upgrade preview leaves run state intact")
	_check(session.upgrade("EXPLOSIVE", cell).is_empty(), "Install secondary upgrade")
	var actual := tower.effective_configuration.behaviors[0]
	_close(actual.parameters.damage, prospective.parameters.damage, "Installed upgrade matches preview")
	var ordinary := TowerConfiguration.resolve(tower.definition, tower.bonuses, tower.upgrades, TILE.ORDINARY, tower.passives).with_support(tower.support_bonuses)
	_close(actual.secondaries[0].parameters.damage, ordinary.behaviors[0].secondaries[0].parameters.damage * 2.0, "Splash damage doubles once")
	_close(actual.secondaries[0].parameters.radius, ordinary.behaviors[0].secondaries[0].parameters.radius, "Splash radius stays fixed")
	_close(actual.secondaries[0].parameters.damage, prospective.secondaries[0].parameters.damage, "Installed secondary matches preview")
	Fixture.configure(session, "STONE", 1)
	preview = session.preview_placement("STONE", Vector2i(4, 0))
	_check(preview.words.is_empty() and session.board_words.size() == 1,
		"Previewing an invalid extension leaves the current word intact")
	_check(session.place("STONE", Vector2i(4, 0)).is_empty() and session.board_words.is_empty()
		and tower.bonuses.is_empty(), "Committing an invalid extension removes the previous bonus")

func _close(actual: float, expected: float, message: String) -> void:
	_check(is_equal_approx(actual, expected), "%s (%s versus %s)" % [message, actual, expected])

func _check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		printerr("terrain_test: ", message)
