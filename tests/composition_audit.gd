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

func _check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		if failures <= 20:
			printerr("Composition audit: ", message)
