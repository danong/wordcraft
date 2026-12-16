extends SceneTree

const Fixture := preload("res://tests/game_fixture.gd")
const STEP := 1.0 / 60.0
const CELL := Vector2i(1, 0)

var failures := 0
var configurations := 0

func _initialize() -> void:
	var corpus := PlayableCorpus.new()
	_check(corpus.corpus_ready, "production catalog loads")
	if not corpus.corpus_ready:
		quit(1)
		return
	var groups := {}
	var equivalent := {}
	for word: String in corpus.catalog:
		var tower := corpus.catalog[word]
		var upgrade := tower.upgrade
		var shape := JSON.stringify([tower.behaviors.map(_behavior_shape),
			upgrade.added_behaviors.map(_behavior_shape), upgrade.modifiers.keys(),
			upgrade.effect_factors.keys(), upgrade.piercing, upgrade.power_bonus > 0.0])
		if not groups.has(shape):
			groups[shape] = []
		groups[shape].append(word)
		var key := upgrade.composition_key(false)
		if not equivalent.has(key):
			equivalent[key] = word

	var sampled := 0
	var synonyms := 0
	var inert := {}
	var inert_everywhere := PackedStringArray()
	var fallback_only := {}
	var on_hit := 0
	var attached := {}
	var contexts: Array[String] = ["AIR", "ICE", "POISON", "FIRE", "VOLCANO", "MINT", "COACH", "THIEF"]
	for group: Array in groups.values():
		group.sort_custom(func(a: String, b: String) -> bool:
			var score_a := corpus.catalog[a].entry.score
			var score_b := corpus.catalog[b].entry.score
			return a < b if score_a == score_b else score_a < score_b)
		var indices := range(group.size()) if group.size() <= 3 else [0, group.size() / 2, group.size() \
			- 1]
		for index: int in indices:
			var word: String = group[index]
			var own := corpus.catalog[word]
			var upgrade := own.upgrade
			var profile := upgrade.composition_key()
			var power_only := UpgradeDefinition.with_power(word, upgrade.score, upgrade.power_bonus)
			var contextual := not upgrade.modifiers.is_empty() or not upgrade.effect_factors.is_empty() \
				or not upgrade.added_behaviors.is_empty() or upgrade.piercing
			var base_signature := JSON.stringify(own.behaviors.map(func(b: GameplayBehavior) -> Array: \
				return b.signature()))
			var peer: String = equivalent[upgrade.composition_key(false)]
			sampled += 1
			for effect: String in upgrade.effect_factors:
				attached[effect] = true
			for behavior in upgrade.added_behaviors:
				on_hit += int(behavior.trigger == GameplayBehavior.Trigger.ON_HIT)
			var self_upgrade := _resolve(own, [upgrade])
			if peer != word:
				synonyms += 1
				_check(_signature(self_upgrade) == _signature(_resolve(own, [corpus.catalog[peer].upgrade])),
					"%s and %s have equivalent contributions" % [word, peer])
			var improved := _visible(self_upgrade) != _visible(_resolve(own, []))
			for context in contexts:
				var recipient := corpus.catalog[context]
				var baseline := _visible(_resolve(recipient, []))
				var installed := _visible(_resolve(recipient, [upgrade]))
				if contextual and installed == _visible(TowerConfiguration.resolve(recipient, {}, \
					[power_only])):
					if not fallback_only.has(context):
						fallback_only[context] = []
					fallback_only[context].append(word)
				if baseline == installed:
					if not inert.has(context):
						inert[context] = []
					inert[context].append(word)
				else:
					improved = true
			if not improved:
				inert_everywhere.append(word)
			var mix: Array[UpgradeDefinition] = [upgrade, corpus.catalog["SPARK"].upgrade, \
				corpus.catalog["VENOM"].upgrade]
			# Keep the representative combinations legal under the duplicate-word rule.
			if word not in ["SPARK", "VENOM"]:
				var terrain: LevelDefinition.Terrain = LevelDefinition.ENHANCEMENTS[sampled % \
					LevelDefinition.ENHANCEMENTS.size()]
				var mixed := _resolve(own, mix, terrain)
				mix.reverse()
				var reordered := _resolve(own, mix, terrain)
				_check(_signature(mixed, true) == _signature(reordered, true), word + \
					" resolves deterministically across slots")
			_check(profile == upgrade.composition_key() and base_signature ==
				JSON.stringify(own.behaviors.map(func(b: GameplayBehavior) -> Array: return b.signature())),
				word + " shared input profiles are immutable")

	_check_commands(corpus)
	_check_combat(corpus)
	var report := PackedStringArray([
		"Composition audit: %d production entries, %d signatures, %d score samples, %d equivalent-word checks, %d configurations" %
		[corpus.catalog.size(), groups.size(), sampled, synonyms, configurations],
		"Attachment coverage: %d direct effect families, %d on-hit contributions in the sample" % \
			[attached.size(), on_hit],
	])
	for context in contexts:
		var unchanged: Array = inert.get(context, [])
		var power: Array = fallback_only.get(context, [])
		report.append("  %s: %d unchanged; %d contextual profiles match power alone (%s)" %
			[context, unchanged.size(), power.size(), ", ".join(power.slice(0, 5))])
	report.append("Unchanged in every sampled context: %d (%s)" % [inert_everywhere.size(), \
		", ".join(inert_everywhere)])
	print("\n".join(report))
	if "--report" in OS.get_cmdline_user_args():
		var file := FileAccess.open("res://build/composition-audit.txt", FileAccess.WRITE)
		_check(file != null, "audit report can be written")
		if file != null:
			file.store_string("\n".join(report) + "\n")
	quit(1 if failures else 0)

func _behavior_shape(behavior: GameplayBehavior) -> Array:
	return [behavior.semantic_id(), [] if behavior.secondary == null else \
		_behavior_shape(behavior.secondary)]

func _resolve(tower: TowerDefinition, upgrades: Array[UpgradeDefinition], terrain := \
	LevelDefinition.Terrain.ORDINARY) -> TowerConfiguration:
	configurations += 1
	var result := TowerConfiguration.resolve(tower, {}, upgrades, terrain)
	var ids := {}
	for resolved in result.behaviors:
		_check(not ids.has(resolved.semantic_id), "unique identity on " + tower.entry.word)
		ids[resolved.semantic_id] = true
		_check_parameters(resolved, tower.entry.word)
	return result

func _check_parameters(resolved: ResolvedBehavior, word: String) -> void:
	var p := resolved.parameters
	var behavior := resolved.behavior
	if behavior.trigger == GameplayBehavior.Trigger.PERIODIC:
		_check(is_finite(p.interval) and p.interval >= TowerConfiguration.MIN_INTERVAL, word + \
			" valid interval")
	if not behavior.delivery.is_empty():
		_check(is_finite(p.reach) and p.reach > 0.0 and is_finite(p.damage) and p.damage > 0.0
			and p.critical >= 0.0 and p.critical <= 1.0, word + " valid attack")
	_check(is_finite(p.radius) and p.radius >= 0.0, word + " valid radius")
	for effect in behavior.effects:
		for value: float in MechanicPresentation.rows(resolved).get(effect, [null, []])[1]:
			_check(is_finite(value) and value >= 0.0, word + " valid " + effect)
	for secondary in resolved.secondaries:
		_check_parameters(secondary, word)

func _signature(configuration: TowerConfiguration, include_identity := false) -> String:
	return JSON.stringify(configuration.behaviors.map(func(b: ResolvedBehavior) -> Array:
		return _behavior_signature(b, include_identity)), "", true, true)

func _behavior_signature(b: ResolvedBehavior, include_identity: bool) -> Array:
	var overrides := {}
	for effect in b.effect_parameters:
		overrides[effect] = b.effect_parameters[effect].signature()
	return [b.semantic_id if include_identity else "", b.behavior.semantic_id(), \
		b.parameters.signature(),
		b.piercing, b.control_impact, b.cooldown_rate, b.displacement_damage_scale, overrides,
		b.secondaries.map(func(secondary: ResolvedBehavior) -> Array:
			return _behavior_signature(secondary, include_identity))]

func _visible(configuration: TowerConfiguration) -> Array:
	var result := []
	for resolved in configuration.behaviors:
		var behavior := resolved.behavior
		if behavior.targeting == GameplayBehavior.Targeting.NONE 				and behavior.trigger in \
			[GameplayBehavior.Trigger.ON_ATTACK, GameplayBehavior.Trigger.ON_KILL] 				and not \
			configuration.behaviors.any(func(candidate: ResolvedBehavior) -> bool:
					return not candidate.behavior.delivery.is_empty()):
			continue
		result.append([behavior.trigger, behavior.targeting, behavior.delivery, \
			MechanicPresentation.rows(resolved),
			resolved.secondaries.map(MechanicPresentation.rows)])
	return result

func _check_commands(corpus: PlayableCorpus) -> void:
	var run := GameSession.new(Fixture.legacy_level(), corpus)
	_check(Fixture.place(run, "AIR", CELL).is_empty(), "place AIR via session")
	_check(Fixture.place(run, "COACH", CELL + Vector2i.RIGHT).is_empty(), "place COACH support")
	var tower := run.tower_at(CELL)
	tower.cooldowns[0] = 0.25
	for word in ["AIR", "LEE", "STONE", "VENOM", "SPARK"]:
		var slot := 1 if word == "STONE" else (2 if word == "VENOM" else 0)
		Fixture.configure(run, word)
		var preview := run.preview_upgrade(word, CELL, slot)
		_check(preview != null and run.upgrade(word, CELL, slot).is_empty(), word + \
			" preview and install")
		_check(_signature(preview, true) == _signature(tower.effective_configuration, true), word + \
			" preview matches commit")
		_check(tower.cooldowns[0] == 0.25, word + " retains base cooldown")
		if word == "AIR" or word == "LEE":
			_check(preview.behaviors.size() == 1, word + " reinforces one aura via the command path")
	tower.cooldowns[1] = 0.75
	var reference := _signature(tower.effective_configuration, true)
	tower.upgrades.reverse()
	tower.resolve()
	_check(_signature(tower.effective_configuration, true) == reference and tower.cooldowns[1] == 0.75,
		"slot rearrangement retains independent source and cooldown")
	var base := tower.configuration_for({"damage": 0.12}, tower.upgrades)
	_check(is_equal_approx(base.behaviors[0].parameters.damage, \
		tower.configuration.behaviors[0].parameters.damage * 1.12),
		"legacy board damage enchantment applies once to the attack")
	var supported := base.with_support(tower.support_bonuses)
	_check(is_equal_approx(supported.behaviors[0].parameters.damage,
		base.behaviors[0].parameters.damage * (1.0 + tower.support_bonuses.damage_boost)), \
			"incoming support applies once")
	var before := _signature(tower.effective_configuration, true)
	var saved := GameSession.from_build_snapshot(run.build_snapshot(), corpus)
	_check(saved != null and _signature(saved.tower_at(CELL).effective_configuration, true) == before
		and saved.tower_at(CELL).cooldowns == tower.cooldowns, \
			"checkpoint preserves identities and cooldowns")
	tower.resolve()
	_check(_signature(tower.effective_configuration, true) == before, \
		"repeated resolution does not compound")

func _check_combat(corpus: PlayableCorpus) -> void:
	var run := GameSession.new(Fixture.legacy_level(), corpus)
	var path := PackedVector2Array([CELL, CELL + Vector2i.RIGHT])
	_check(Fixture.place(run, "AIR", CELL).is_empty(), "place aura")
	var aura := run.tower_at(CELL)
	var original := aura.configuration.behaviors[0].parameters
	_check(Fixture.upgrade(run, "AIR", CELL).is_empty(), "reinforce aura")
	var upgraded := aura.configuration.behaviors[0].parameters
	var target := Fixture.spawn_enemy(run.combat, path, 0.3)
	BehaviorExecution.tick(run.combat, aura, STEP, run.rng)
	_check(run.combat.events.size() == 1 and upgraded.interval == original.interval
		and upgraded.damage > original.damage and is_equal_approx(target.hp, 100.0 - upgraded.damage),
		"reinforced aura launches one stronger hit at the original cadence")
	run = GameSession.new(Fixture.legacy_level(), corpus)
	_check(Fixture.place(run, "ICE", CELL).is_empty(), "place control tower")
	var tower := run.tower_at(CELL)
	_check(Fixture.upgrade(run, "SPARK", CELL).is_empty(), "attach lightning to control")
	_check(Fixture.upgrade(run, "BOLT", CELL).is_empty(), "reinforce lightning with a different word")
	var attack := tower.effective_configuration.behaviors[0]
	var enemy := Fixture.spawn_enemy(run.combat, path, 0.3)
	BehaviorExecution.tick(run.combat, tower, STEP, run.rng)
	_check(attack.control_impact and enemy.hp < 100.0 - attack.parameters_for("lightning").damage
		and enemy.status.chill > 0.0, "control impact survives lightning attachment")
	_check(attack.parameters_for("lightning").damage > attack.parameters.damage *
		corpus.upgrade_for("SPARK").effect_factors.lightning.damage, "lightning attachments reinforce")
	run = GameSession.new(Fixture.legacy_level(), corpus)
	_check(Fixture.place(run, "POISON", CELL).is_empty(), "place production poison")
	tower = run.tower_at(CELL)
	for word in ["VENOM", "TOXIC", "FIRE"]:
		_check(Fixture.upgrade(run, word, CELL).is_empty(), "install " + word)
	attack = tower.effective_configuration.behaviors[0]
	enemy = Fixture.spawn_enemy(run.combat, path, 0.3, 1000.0)
	# Isolate the projectile; FIRE also contributes a separate pulse.
	_check(tower.configuration.behaviors.size() == 2, "the pulse is an independent attack")
	tower.cooldowns[1] = 1.0
	for index in EnemyStatus.POISON_LIMIT + 2:
		tower.cooldowns[0] = 0.0
		BehaviorExecution.tick(run.combat, tower, STEP, run.rng)
		_check(enemy.status.poison_stacks.size() == mini(index + 1, EnemyStatus.POISON_LIMIT),
			"one reinforced poison stack per launch within the runtime cap")
	_check(is_equal_approx(enemy.status.poison_stacks[0].timing.y, \
		attack.parameters_for("poison").intensity)
		and enemy.status.burn_damage > 0.0, "combat consumes reinforced poison and burn parameters")

func _check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		if failures <= 20:
			printerr("Composition audit: ", message)
