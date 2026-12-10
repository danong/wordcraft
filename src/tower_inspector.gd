extends ScrollContainer

signal slot_previewed(slot: int)
signal slot_chosen(slot: int)

const BoardWords := preload("res://src/board_words.gd")
const Palette := preload("res://src/ui_theme.gd")

var _body: VBoxContainer
var _heading: Label
var _tower: VBoxContainer
var _preview: Label
var _upgrade: Label
var _words: Label

func _ready() -> void:
	horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	follow_focus = true
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	_body = VBoxContainer.new()
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.add_theme_constant_override("separation", 12)
	add_child(_body)
	_heading = _label(_body, "TOWER INSPECTOR", 13, Palette.MUTED)
	_tower = VBoxContainer.new()
	_tower.add_theme_constant_override("separation", 7)
	_body.add_child(_tower)
	_preview = _label(_body, "", 13, Palette.WORD)
	_words = _label(_body, "", 13, Palette.WORD)
	set_preview([])
	refresh(null, null, [])

func refresh(definition: TowerDefinition, selected: TowerInstance, words: Array[Dictionary],
		upgrade_word: String = "", slot_actions := false, upgrade_error := "") -> void:
	_heading.text = "TOWER INSPECTOR"
	if not upgrade_word.is_empty():
		_heading.text = "UPGRADE PREVIEW"
	elif selected == null and definition != null:
		_heading.text = "TOWER PREVIEW"
	for child: Node in _tower.get_children():
		_tower.remove_child(child)
		child.queue_free()
	_words.visible = not words.is_empty()
	_words.text = "BOARD WORDS\n" + _word_summaries(words)
	_upgrade = null
	if definition == null:
		_label(_tower, "Select a tower to inspect it, or compose a word to preview its stats.", 15, Palette.MUTED)
		return

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 8)
	_tower.add_child(header)
	var title := _label(header, definition.entry.word, 23, Palette.tower_color(definition))
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var score := _label(header, "%d pts" % definition.entry.score, 14, Palette.MUTED)
	score.autowrap_mode = TextServer.AUTOWRAP_OFF
	if selected != null:
		_show_slots(selected, upgrade_word, slot_actions, upgrade_error)
		_upgrade = _label(_tower, "", 13, Palette.ACCENT)
		_upgrade.hide()
	var configuration := selected.effective_configuration if selected != null else TowerConfiguration.resolve(definition, {})
	var multiple := configuration.behaviors.size() > 1
	for resolved in configuration.behaviors:
		if multiple:
			_tower.add_child(HSeparator.new())
		var source := _behavior_source(resolved, selected)
		var standard := definition.entry.standard and definition.behaviors.has(resolved.specification)
		_show_behavior(resolved, standard, source)

	if selected != null:
		_show_received_support(selected)
		var enchantments := words.filter(func(item: Dictionary) -> bool:
			return item["members"].has(selected.cell))
		if not enchantments.is_empty():
			_label(_tower, "ENCHANTMENTS\n" + _word_summaries(enchantments), 13, Palette.ACCENT)

	var senses := definition.entry.senses
	if not senses.is_empty():
		_tower.add_child(HSeparator.new())
		_label(_tower, senses[definition.entry.selected_sense], 13, Palette.MUTED)

func _show_slots(tower: TowerInstance, word: String, slot_actions: bool, upgrade_error: String) -> void:
	_label(_tower, "UPGRADE SLOTS", 13, Palette.MUTED)
	for index in range(tower.upgrades.size()):
		var upgrade := tower.upgrades[index]
		var current := "%d  %s" % [index + 1, upgrade.word if upgrade != null else "Available"]
		if not slot_actions or word.is_empty():
			_label(_tower, current, 13, Palette.INK)
			continue
		var button := Button.new()
		button.text = current + (" · Replace" if upgrade != null else " · Add")
		button.tooltip_text = "Replace with %s. Spent letters are not returned." % word if upgrade != null else "Apply %s." % word
		if not upgrade_error.is_empty():
			button.disabled = true
			button.tooltip_text = upgrade_error
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		button.mouse_entered.connect(slot_previewed.emit.bind(index))
		button.focus_entered.connect(slot_previewed.emit.bind(index))
		button.pressed.connect(slot_chosen.emit.bind(index))
		_tower.add_child(button)
	if not slot_actions and not word.is_empty():
		_label(_tower, "Click this tower to choose a slot.", 13, Palette.MUTED)

func set_upgrade_preview(title: String, before: TowerConfiguration, after: TowerConfiguration,
		interpretation := "") -> void:
	if _upgrade == null:
		return
	_upgrade.visible = not title.is_empty()
	_upgrade.add_theme_color_override("font_color", Palette.ACCENT if after != null else Palette.MUTED)
	_upgrade.text = title
	if after == null:
		return
	var previous := _behaviors_by_specification(before)
	var prospective := _behaviors_by_specification(after)
	for specification: GameplayBehavior in previous:
		if not prospective.has(specification):
			_upgrade.text += "\nRemoves " + _behavior_title(specification)
	for specification: GameplayBehavior in prospective:
		var updated := _mechanics(prospective[specification])
		var changes := PackedStringArray()
		var heading := _behavior_title(specification)
		if not previous.has(specification):
			heading = "Adds " + heading
			for description: String in updated.values():
				changes.append(description)
		else:
			var current := _mechanics(previous[specification])
			for key: Variant in current:
				if not updated.has(key):
					changes.append("Removes " + current[key])
			for key: Variant in updated:
				if not current.has(key):
					changes.append("Adds " + updated[key])
				elif updated[key] != current[key]:
					changes.append("%s → %s" % [current[key], updated[key]])
		if not changes.is_empty():
			_upgrade.text += "\n\n%s\n%s" % [heading, "\n".join(changes)]
	if _upgrade.text == title:
		_upgrade.text += "\nNo change in mechanics."
	if not interpretation.is_empty():
		_upgrade.text += "\n\n" + interpretation

func _behaviors_by_specification(configuration: TowerConfiguration) -> Dictionary[GameplayBehavior, ResolvedBehavior]:
	var result: Dictionary[GameplayBehavior, ResolvedBehavior] = {}
	for resolved in configuration.behaviors:
		result[resolved.specification] = resolved
	return result

func _mechanics(resolved: ResolvedBehavior) -> Dictionary:
	var summary := {}
	var stats := resolved.parameters
	var effects := resolved.behavior.effects
	if resolved.behavior.delivery.is_empty():
		for effect: String in effects:
			summary[effect] = _utility_description(resolved, effect)
		return summary
	summary["range"] = "Range %.2f cells" % stats.reach
	summary["interval"] = "Interval %.2f s" % stats.interval
	if effects.has("physical"):
		summary["impact"] = "Impact %.2f" % stats.damage
	elif resolved.control_impact:
		summary["impact"] = "Impact %.2f" % (stats.damage * EffectResolution.CONTROL_DAMAGE_FACTOR)
	if stats.radius > 0.0:
		summary["radius"] = "%s %.2f cells" % [_radius_label(resolved.behavior.delivery), stats.radius]
	if resolved.piercing:
		summary["piercing"] = "Pierce · Up to two more enemies along the projectile's path."
	if effects.has("physical") and stats.critical > 0.0:
		summary["critical"] = "Crit chance %.0f%%" % (stats.critical * 100.0)
	for effect: String in effects:
		if effect != "physical":
			summary[effect] = _effect_description(effect, resolved.parameters_for(effect))
	for secondary in resolved.secondaries:
		summary[secondary.specification] = _secondary_description(secondary)
	return summary

func _behavior_title(behavior: GameplayBehavior) -> String:
	if behavior.effects.has("coins"):
		return "Income"
	if behavior.targeting == GameplayBehavior.Targeting.NEARBY_ALLIES:
		return "Support aura"
	return behavior.delivery.capitalize() + " attack"

func _behavior_source(resolved: ResolvedBehavior, tower: TowerInstance) -> String:
	if tower != null:
		for upgrade: UpgradeDefinition in tower.upgrades:
			if upgrade != null and (upgrade.added_behaviors.has(resolved.specification)
					or upgrade.added_behavior == resolved.specification):
				return upgrade.word
	return ""

func _secondary_description(resolved: ResolvedBehavior) -> String:
	var stats := resolved.parameters
	var behavior := resolved.behavior
	var conditional := behavior.hit_condition == GameplayBehavior.HitCondition.PRIMARY_ALREADY_POISONED
	if behavior.targeting == GameplayBehavior.Targeting.IMPACT_AREA and behavior.effects == ["physical"] and not conditional:
		return "On impact · Explosion deals %.2f physical damage within %.2f cells." % [stats.damage, stats.radius]
	if behavior.targeting == GameplayBehavior.Targeting.NEARBY_ENEMIES and behavior.effects == ["poison"] and conditional:
		return "Spread · %.2f poison/s within %.2f cells on hitting a poisoned target." % [stats.intensity, stats.radius]
	var heading := "On hit · Surviving targets"
	match behavior.targeting:
		GameplayBehavior.Targeting.IMPACT_AREA:
			heading = "On impact · Enemies within %.2f cells" % stats.radius
		GameplayBehavior.Targeting.NEARBY_ENEMIES:
			heading = "On impact · Other enemies within %.2f cells" % stats.radius
	if conditional:
		heading += " when the primary target was already poisoned"
	var descriptions := PackedStringArray([heading])
	for effect in behavior.effects:
		match effect:
			"physical": descriptions.append("%.2f physical damage." % stats.damage)
			"lightning": descriptions.append("%.2f lightning damage." % stats.damage)
			_: descriptions.append(_effect_description(effect, stats))
	return "\n".join(descriptions)

func _show_behavior(resolved: ResolvedBehavior, standard: bool, source: String) -> void:
	var behavior := resolved.behavior
	var delivery := behavior.delivery
	var subtype := _behavior_title(behavior)
	if not source.is_empty():
		subtype += " · " + source
	if delivery.is_empty():
		_label(_tower, subtype, 14, Palette.MUTED)
		_show_utility(resolved)
		return
	var modifier := behavior.modifier
	if standard:
		subtype += " · Standard"
	if not modifier.is_empty():
		subtype += " · " + modifier.capitalize()
	if resolved.piercing and modifier != "pierce":
		subtype += " · Pierce"
	_label(_tower, subtype, 14, Palette.MUTED)

	var stats := resolved.parameters
	var effects := behavior.effects
	var metrics := GridContainer.new()
	metrics.columns = 2
	metrics.add_theme_constant_override("h_separation", 18)
	metrics.add_theme_constant_override("v_separation", 3)
	_tower.add_child(metrics)
	_stat(metrics, "Range", "%.1f cells" % stats.reach)
	_stat(metrics, "Interval", "%.2f s" % stats.interval)
	if effects.has("physical"):
		_stat(metrics, "Impact", "%.1f" % stats.damage)
	elif resolved.control_impact:
		_stat(metrics, "Impact", "%.1f" % (stats.damage * EffectResolution.CONTROL_DAMAGE_FACTOR))
	if stats.radius > 0.0:
		_stat(metrics, _radius_label(delivery), "%.1f cells" % stats.radius)
	if effects.has("physical") and stats.critical > 0.0:
		_stat(metrics, "Crit chance", "%.0f%%" % (stats.critical * 100.0))

	var delivery_description := _delivery_description(delivery)
	if not delivery_description.is_empty():
		_label(_tower, delivery_description, 13, Palette.MUTED)
	if resolved.piercing:
		_label(_tower, "Hits up to two more enemies along the projectile's path.", 13, Palette.MUTED)
	if effects.has("physical") and stats.critical > 0.0:
		_label(_tower, "Critical hits deal ×%.1f impact." % BehaviorExecution.CRITICAL_FACTOR, 13, Palette.MUTED)
	for effect: String in effects:
		_label(_tower, _effect_description(effect, resolved.parameters_for(effect)), 13, Palette.effect_color(effect))
	for secondary in resolved.secondaries:
		_label(_tower, _secondary_description(secondary), 13, Palette.MUTED)

func _show_utility(resolved: ResolvedBehavior) -> void:
	for effect: String in resolved.behavior.effects:
		var description := _utility_description(resolved, effect)
		_label(_tower, description, 13, Palette.effect_color(effect))

func _show_received_support(tower: TowerInstance) -> void:
	var bonuses: PackedStringArray = []
	for effect: String in ["attack_rate", "damage_boost", "range_boost", "behavior_rate"]:
		var amount: float = tower.support_bonuses.get(effect, 0.0)
		if amount > 0.0:
			bonuses.append("+%s%% %s" % [String.num(amount * 100.0, 1), _support_capability(effect)])
	if not bonuses.is_empty():
		_label(_tower, "NEARBY SUPPORT\n" + "\n".join(bonuses), 13, Palette.ACCENT)

func _utility_description(resolved: ResolvedBehavior, effect: String) -> String:
	var stats := resolved.parameters_for(effect)
	var behavior := resolved.behavior
	if effect == "coins":
		var timing := ""
		match behavior.trigger:
			GameplayBehavior.Trigger.PERIODIC:
				timing = "every %.2f s during combat" % stats.interval
			GameplayBehavior.Trigger.ON_ATTACK:
				timing = "per attack"
			GameplayBehavior.Trigger.ON_KILL:
				if behavior.targeting == GameplayBehavior.Targeting.NEARBY_DEATH:
					timing = "per enemy death within %.1f cells" % stats.radius
				else:
					timing = "per credited kill"
			GameplayBehavior.Trigger.ON_WAVE_CLEAR:
				timing = "per cleared wave"
		return "+%s coins %s." % [String.num(stats.coin_amount, 2), timing]
	var capability := _support_capability(effect)
	if not capability.is_empty():
		return "Nearby towers gain +%s%% %s within %.1f cells." % [String.num(stats.intensity * 100.0, 1), capability, stats.radius]
	return _effect_description(effect, stats)

func _support_capability(effect: String) -> String:
	match effect:
		"attack_rate": return "attack frequency"
		"damage_boost": return "damage"
		"range_boost": return "attack range"
		"behavior_rate": return "periodic behavior frequency"
	return ""

func set_preview(words: Array[Dictionary]) -> void:
	_preview.visible = not words.is_empty()
	_preview.text = "FORMS\n" + _word_summaries(words)

func _stat(parent: GridContainer, caption: String, value: String) -> void:
	var name_label := _label(parent, caption, 14, Palette.MUTED)
	name_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	var metric := _label(parent, value, 14, Palette.INK)
	metric.autowrap_mode = TextServer.AUTOWRAP_OFF
	metric.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	metric.size_flags_horizontal = Control.SIZE_EXPAND_FILL

func _label(parent: Container, value: String, font_size: int, tint: Color) -> Label:
	var label := Palette.label(value, font_size, tint)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(label)
	return label

func _word_summaries(words: Array[Dictionary]) -> String:
	var summaries: PackedStringArray = []
	for item: Dictionary in words:
		summaries.append(BoardWords.describe(item))
	return "\n".join(summaries)

func _radius_label(delivery: String) -> String:
	return "Jump range" if delivery == "chain" else "Area radius"

func _delivery_description(delivery: String) -> String:
	match delivery:
		"aura": return "Hits every enemy within tower range."
		"beam": return "Hits enemies along a line through the target."
		"pulse": return "Hits enemies around the target."
		"field": return "Leaves a field at the target for %d pulses, %.2f s apart." % [Combat.FIELD_PULSES, Combat.FIELD_INTERVAL]
		"chain": return "Jumps to up to two more enemies, hitting each enemy once."
		"swarm": return "Attacks the three nearest enemies in range."
	return ""

func _effect_description(effect: String, stats: BehaviorParameters) -> String:
	var duration: float = stats.duration
	var intensity: float = stats.intensity
	match effect:
		"physical": return "Armor reduces physical impact. Frozen enemies take ×%.1f physical impact." % (1.0 + EnemyStatus.FREEZE_DAMAGE_BONUS)
		"lightning": return "Lightning · %.1f damage. Wet enemies conduct up to %d jumps of %.0f%% damage, %.1f cells each." % [
			stats.damage, BehaviorExecution.CONDUCTION_HOPS, BehaviorExecution.CONDUCTION_DAMAGE_FACTOR * 100.0,
			BehaviorExecution.CONDUCTION_RANGE]
		"poison": return "Poison · %.1f/s for %.1f s. Stacks up to %d times." % [intensity, duration, EnemyStatus.POISON_LIMIT]
		"burn": return "Burn · %.1f/s for %.1f s. Poison adds %.0f%% burn damage. Oil adds %.0f%%." % [
			intensity * EffectResolution.BURN_RATE_FACTOR, duration, EnemyStatus.POISON_BURN_BONUS * 100.0,
			EnemyStatus.OIL_BURN_BONUS * 100.0]
		"bleed": return "Bleed · %.1f/s for %.1f s. Keeps the strongest rate." % [intensity * EffectResolution.BLEED_RATE_FACTOR, duration]
		"slow": return "Slow · %.0f%% less speed for %.1f s." % [EnemyStatus.SLOW_SPEED_PENALTY * 100.0, duration * EffectResolution.SLOW_DURATION_FACTOR]
		"chill": return "Chill · %.0f%% less speed for %.1f s. A second chill freezes for %.2f s." % [EnemyStatus.SLOW_SPEED_PENALTY * 100.0, duration, EnemyStatus.freeze_duration(duration)]
		"stun": return "Stun · Stops movement for %.2f s." % EffectResolution.stun_duration(duration)
		"wet": return "Wet · Conducts lightning for %.1f s." % duration
		"oil": return "Oil · Takes %.0f%% more burn damage for %.1f s." % [EnemyStatus.OIL_BURN_BONUS * 100.0, duration]
		"vulnerability": return "Vulnerability · Takes %.0f%% more damage for %.1f s." % [EnemyStatus.VULNERABILITY_BONUS * 100.0, duration]
		"sunder": return "Sunder · Removes up to %.0f armor for %.1f s." % [EnemyStatus.SUNDER_ARMOR, duration]
		"root": return "Root · Stops movement and anchors against pull and knockback for %.2f s." % minf(duration, EffectResolution.ROOT_DURATION_LIMIT)
		"knockback": return "Knockback · Pushes enemies back %.1f cells." % EffectResolution.knockback_distance(stats.damage)
		"pull": return "Pull · Moves enemies up to %.1f cells along their route toward the attack center." % EffectResolution.PULL_DISTANCE
		"rewind": return "Rewind · Moves enemies back %.2f s at their normal speed, even when rooted." % EffectResolution.REWIND_SECONDS
		"contagion": return "Contagion · For %.1f s, poison can jump at %.0f%% strength to an unpoisoned neighbor within %.2f cells every %.1f s." % [
			duration, EnemyStatus.CONTAGION_INTENSITY_FACTOR * 100.0, EnemyStatus.CONTAGION_RADIUS, EnemyStatus.CONTAGION_INTERVAL]
		"volatile": return "Volatile · If killed within %.1f s, blasts enemies within %.1f cells for %.1f damage." % [duration, Combat.DEATH_RADIUS, intensity * EffectResolution.VOLATILE_DAMAGE_FACTOR]
	return effect.capitalize()
