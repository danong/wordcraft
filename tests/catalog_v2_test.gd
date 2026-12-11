extends SceneTree

const Catalog := preload("res://src/semantic_catalog.gd")
const Fixture := preload("res://tests/game_fixture.gd")
const CATALOG := "res://tests/fixtures/catalog_v2.json"
const DICTIONARY := "res://tests/fixtures/dictionary_v2.txt"
const GENERATED_CATALOG := "res://tests/fixtures/catalog_v2_generated.json"
const GENERATED_DICTIONARY := "res://tests/fixtures/dictionary_v2_generated.txt"

var failures: Array[String] = []

func _initialize() -> void:
	_test_validation()
	_test_session()
	_test_generated_catalog()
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

func _test_generated_catalog() -> void:
	var result := Catalog.read_catalog(GENERATED_CATALOG, GameSession.normalize, GameSession.score)
	if not result.error.is_empty():
		_check(false, result.error)
		return
	var source: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(GENERATED_CATALOG))
	var session := Fixture.catalog_session(GENERATED_CATALOG, GENERATED_DICTIONARY)
	_check(result.version == 2 and session.corpus_ready and session.catalog.size() == source.words.size(),
		"load every generated V2 catalog row into a playable session")
	if not session.corpus_ready:
		return

	var carrier_word := ""
	var burn_word := ""
	var income_word := ""
	var support_word := ""
	var area_word := ""
	for definition: TowerDefinition in result.entries.values():
		var first := definition.behaviors[0]
		if carrier_word.is_empty() and first.delivery == "projectile" and first.effects == ["physical"]:
			carrier_word = definition.entry.word
		if burn_word.is_empty() and definition.upgrade.effect_factors.has("burn") \
				and definition.behaviors.any(func(behavior: GameplayBehavior) -> bool: return "burn" in behavior.effects):
			burn_word = definition.entry.word
		if income_word.is_empty() and definition.behaviors.any(_is_periodic_income) \
				and definition.upgrade.added_behaviors.any(_is_periodic_income):
			income_word = definition.entry.word
		if support_word.is_empty() and definition.behaviors.any(_is_ally_support):
			support_word = definition.entry.word
		if area_word.is_empty() and definition.upgrade.added_behaviors.any(_is_periodic_area_attack):
			area_word = definition.entry.word
	_check(not carrier_word.is_empty(), "generated sample includes a physical projectile tower")
	_check(not burn_word.is_empty(), "generated sample includes a tower and upgrade that both burn")
	_check(not income_word.is_empty(), "generated sample includes a tower and upgrade with periodic income")
	_check(not support_word.is_empty(), "generated sample includes allied support")
	_check(not area_word.is_empty(), "generated sample includes an independent area attack upgrade")
	if [carrier_word, burn_word, income_word, support_word, area_word].has(""):
		return

	var carrier_cell := Vector2i(1, 1)
	var income_cell := Vector2i(8, 1)
	for placement: Array in [[carrier_word, carrier_cell], [income_word, income_cell], [support_word, Vector2i(2, 1)]]:
		var error := Fixture.place(session, placement[0], placement[1])
		if not error.is_empty():
			_check(false, "generated %s placement: %s" % [placement[0], error])
			return
	var carrier := session.tower_at(carrier_cell)
	_check(not carrier.support_bonuses.is_empty(), "generated support reaches a neighboring tower")
	session.rack = burn_word
	var preview := session.preview_upgrade(burn_word, carrier_cell, 0)
	var upgrade_error := session.upgrade(burn_word, carrier_cell, 0)
	if preview == null or not upgrade_error.is_empty():
		_check(false, "generated burn upgrade can be previewed and installed: " + upgrade_error)
		return
	var installed := carrier.effective_configuration.behaviors[0]
	_check(installed.behavior.effects.has("burn") and preview.behaviors[0].behavior.effects == installed.behavior.effects
		and is_equal_approx(preview.behaviors[0].parameters_for("burn").intensity, installed.parameters_for("burn").intensity),
		"generated upgraded attack matches its preview and retains burning damage")

	var income := session.tower_at(income_cell)
	var income_error := Fixture.upgrade(session, income_word, income_cell, 0)
	if not income_error.is_empty():
		_check(false, "generated income upgrade installs: " + income_error)
		return
	var base_income := 0.0
	var added_income := 0.0
	var legacy := TowerConfiguration.resolve(income.definition, income.bonuses, income.upgrades, income.terrain, false)
	for resolved in legacy.behaviors:
		if not _is_periodic_income(resolved.behavior):
			continue
		var payout_rate := resolved.parameters.coin_amount / resolved.parameters.interval
		if resolved.specification in income.upgrades[0].added_behaviors:
			added_income += payout_rate
		else:
			base_income += payout_rate
	var income_indexes: Array[int] = []
	var combined_income := 0.0
	for index in income.configuration.behaviors.size():
		var resolved := income.configuration.behaviors[index]
		if _is_periodic_income(resolved.behavior):
			income_indexes.append(index)
			combined_income += resolved.parameters.coin_amount / resolved.parameters.interval
	_check(income_indexes.size() == 1 and added_income > 0.0 and added_income < base_income
		and is_equal_approx(combined_income, base_income + added_income),
		"generated self-upgrade combines periodic income at the same payout rate")
	var area_slot := 0 if area_word == income_word else 1
	if area_slot == 1:
		var area_error := Fixture.upgrade(session, area_word, income_cell, area_slot)
		if not area_error.is_empty():
			_check(false, "generated area attack installs on the income tower: " + area_error)
			return
	var area_upgrade := income.upgrades[area_slot]
	_check(income.configuration.behaviors.any(func(resolved: ResolvedBehavior) -> bool:
		return resolved.specification in area_upgrade.added_behaviors and _is_periodic_area_attack(resolved.behavior)),
		"generated area attack resolves independently on the income tower")

	_check(session.start_wave(), "start combat with the generated sample")
	var route := PackedVector2Array([Vector2(1, 2), Vector2(4, 2)])
	var enemy := Fixture.spawn_enemy(session.combat, route, 0.0)
	var area_route := PackedVector2Array([Vector2(8, 2), Vector2(11, 2)])
	var primary := Fixture.spawn_enemy(session.combat, area_route, 0.0)
	var neighbor := Fixture.spawn_enemy(session.combat, area_route, 0.15)
	Fixture.advance(session)
	_check(enemy.status.burn > 0.0 and enemy.status.burn_source == carrier and enemy.hp < enemy.max_hp,
		"generated upgraded projectile applies burn during combat")
	for target: Combat.Enemy in [primary, neighbor]:
		_check(session.combat.events.any(func(event: GameplayEvent) -> bool:
			return event.kind == GameplayEvent.Kind.HIT and event.source == income and event.target == target),
			"generated area attack hits enemies around the income tower's target")
	_check(income_indexes.all(func(index: int) -> bool: return income.cooldowns[index] > 0.0),
		"generated stacked periodic income executes in combat")

func _is_periodic_income(behavior: GameplayBehavior) -> bool:
	return behavior.trigger == GameplayBehavior.Trigger.PERIODIC and behavior.effects.has("coins")

func _is_ally_support(behavior: GameplayBehavior) -> bool:
	return behavior.trigger == GameplayBehavior.Trigger.PASSIVE and behavior.targeting == GameplayBehavior.Targeting.NEARBY_ALLIES

func _is_periodic_area_attack(behavior: GameplayBehavior) -> bool:
	return behavior.trigger == GameplayBehavior.Trigger.PERIODIC and behavior.delivery in ["pulse", "field"]
