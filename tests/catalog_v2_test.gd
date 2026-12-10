extends SceneTree

const Catalog := preload("res://src/semantic_catalog.gd")
const Fixture := preload("res://tests/game_fixture.gd")
const CATALOG := "res://tests/fixtures/catalog_v2.json"
const DICTIONARY := "res://tests/fixtures/dictionary_v2.txt"

var failures: Array[String] = []

func _initialize() -> void:
	_test_validation()
	_test_session()
	for failure in failures:
		printerr("catalog_v2_test: " + failure)
	if failures.is_empty():
		print("catalog_v2_test: all checks passed")
	quit(0 if failures.is_empty() else 1)

func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)

func _test_validation() -> void:
	var source: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(CATALOG))
	var cases: Array = JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/catalog_v2_invalid.json"))
	for invalid: Dictionary in cases:
		var bad_row: Dictionary = source.words[0].duplicate(true)
		bad_row[invalid.field] = invalid.value
		var invalid_catalog := {"version": 2, "fallback_power": source.fallback_power, "words": [source.words[1], bad_row]}
		var result := Catalog.load_source(JSON.stringify(invalid_catalog), GameSession.normalize, GameSession.score)
		_check(result.entries.is_empty() and result.error.contains("SNIPER") and result.error.contains(invalid.error),
			"reject %s atomically with word and field, got %s" % [invalid.field, result.error])
	var duplicate := {"version": 2, "fallback_power": 0.1, "words": [source.words[0], source.words[0]]}
	var result := Catalog.load_source(JSON.stringify(duplicate), GameSession.normalize, GameSession.score)
	_check(result.entries.is_empty() and result.error.contains("SNIPER"), "reject duplicate word")
	duplicate.words.pop_back()
	duplicate.fallback_power = true
	result = Catalog.load_source(JSON.stringify(duplicate), GameSession.normalize, GameSession.score)
	_check(result.entries.is_empty() and result.error.contains("fallback_power"), "reject invalid fallback power")

func _test_session() -> void:
	var session := Fixture.catalog_session(CATALOG, DICTIONARY)
	var sniper_cell := Vector2i(1, 1)
	var volcano_cell := Vector2i(8, 1)
	var mint_cell := Vector2i(1, 0)
	var coach_cell := Vector2i(2, 0)
	var fallback_cell := Vector2i(13, 11)
	for placement: Array in [["SNIPER", sniper_cell], ["VOLCANO", volcano_cell], ["MINT", mint_cell],
			["COACH", coach_cell], ["SWARM", fallback_cell]]:
		var error := Fixture.place(session, placement[0], placement[1])
		if not error.is_empty():
			_check(false, "%s placement: %s" % [placement[0], error])
			return
	var sniper := session.tower_at(sniper_cell)
	var volcano := session.tower_at(volcano_cell)
	var mint := session.tower_at(mint_cell)
	var fallback := session.tower_at(fallback_cell)
	_check(is_equal_approx(sniper.configuration.behaviors[0].parameters.reach, 4.8), "score-scaled attack reach")
	_check(is_equal_approx(sniper.support_bonuses.get("damage_boost", 0), 0.22), "COACH supports a neighbor")
	_check(fallback.definition.entry.standard and fallback.definition.behaviors[0].delivery == "projectile",
		"dictionary-only SWARM uses the standard tower")
	_check(session.definition_for("CART").entry.standard and session.definition_for("CART").upgrade != null,
		"explicit tower fallback retains specialized upgrade")
	_check(is_equal_approx(session.definition_for("BANK").upgrade.power_bonus, 0.14),
		"explicit upgrade fallback uses catalog power with specialized tower")
	_check(Fixture.upgrade(session, "SWARM", fallback_cell).is_empty(), "install dictionary-only upgrade")
	_check(is_equal_approx(fallback.upgrades[0].power_bonus, 0.14), "dictionary-only score-scaled fallback power")

	_check(Fixture.upgrade(session, "MAGNET", fallback_cell).is_empty(), "install an extra attack")
	var added_attack := fallback.configuration.behaviors[1]
	var magnet_damage := (2.3 + 0.84 * 9) * 0.63 * 1.14
	_check(added_attack.behavior.delivery == "pulse" and added_attack.behavior.effects == ["pull"]
		and is_equal_approx(added_attack.parameters.damage, magnet_damage), "added attack uses the upgrade word score")

	var original_field_reach := volcano.configuration.behaviors[0].parameters.reach
	var original_projectile_reach := volcano.configuration.behaviors[1].parameters.reach
	volcano.cooldowns[0] = 0.25
	session.rack = "SNIPER"
	var preview := session.preview_upgrade("SNIPER", volcano_cell, 2)
	_check(session.upgrade("SNIPER", volcano_cell, 2).is_empty(), "install SNIPER in slot 2")
	_check(is_equal_approx(volcano.cooldowns[0], 0.25), "retain field cooldown after upgrade")
	if preview != null:
		_check(is_equal_approx(preview.behaviors[0].parameters.reach, volcano.configuration.behaviors[0].parameters.reach),
			"preview and installation agree")
	else:
		_check(false, "valid upgrade can be previewed")
	_check(is_equal_approx(volcano.configuration.behaviors[0].parameters.reach, original_field_reach * 1.18)
		and is_equal_approx(volcano.configuration.behaviors[1].parameters.reach, original_projectile_reach * 1.18),
		"reach modifier applies to both attack behaviors")
	_check(Fixture.upgrade(session, "VOLCANO", volcano_cell, 0).is_empty(), "install VOLCANO")
	var field := volcano.configuration.behaviors[0]
	var projectile := volcano.configuration.behaviors[1]
	_check(field.behavior.effects.count("burn") == 1 and projectile.behavior.effects.count("burn") == 1,
		"merge duplicate burns and attach burn to both attacks")
	_check(field.secondaries.is_empty() and projectile.secondaries.size() == 1,
		"one on-hit behavior per compatible projectile, zero on the field")
	var reordered: Array[UpgradeDefinition] = [volcano.upgrades[2], null, volcano.upgrades[0]]
	var reordered_config := TowerConfiguration.resolve(volcano.definition, volcano.bonuses, reordered)
	_check(is_equal_approx(reordered_config.behaviors[1].parameters.damage, projectile.parameters.damage)
		and reordered_config.behaviors[1].behavior.effects == projectile.behavior.effects, "slot order preserves resolution")

	_check(Fixture.upgrade(session, "MINT", mint_cell, 0).is_empty(), "install income on an economy tower")
	_check(Fixture.upgrade(session, "COACH", mint_cell, 1).is_empty(), "install support on an economy tower")
	_check(is_equal_approx(sniper.support_bonuses.get("damage_boost", 0), 0.33), "support upgrade contributes a weaker aura")
	_check(session.start_wave(), "start combat")
	volcano.cooldowns[0] = 0.0
	var route := PackedVector2Array([Vector2(8, 2), Vector2(11, 2)])
	var enemy := Fixture.spawn_enemy(session.combat, route, 0.0)
	Fixture.advance(session)
	var splashes := session.combat.attacks.filter(func(attack: Combat.Attack) -> bool: return attack.delivery == "splash")
	_check(splashes.size() == 1, "secondary fires once in combat")
	_check(not session.combat.fields.is_empty() and enemy.status.burn > 0 and enemy.hp < enemy.max_hp,
		"field and projectile execute with burn and damage")
	_check(session.coins == 2, "base and added periodic income pay during combat")
