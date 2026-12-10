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
		upgrade_word: String = "", slot_actions := false) -> void:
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
		_show_slots(selected, upgrade_word, slot_actions)
		_upgrade = _label(_tower, "", 13, Palette.ACCENT)
		_upgrade.hide()
	var configuration := selected.configuration if selected != null else TowerConfiguration.resolve(definition, {})
	for resolved in configuration.behaviors:
		_show_behavior(resolved, definition.entry.standard)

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

func _show_slots(tower: TowerInstance, word: String, slot_actions: bool) -> void:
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
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		button.mouse_entered.connect(slot_previewed.emit.bind(index))
		button.focus_entered.connect(slot_previewed.emit.bind(index))
		button.pressed.connect(slot_chosen.emit.bind(index))
		_tower.add_child(button)
	if not slot_actions and not word.is_empty():
		_label(_tower, "Click this tower to choose a slot.", 13, Palette.MUTED)

func set_upgrade_preview(title: String, before: TowerConfiguration, after: TowerConfiguration) -> void:
	if _upgrade == null:
		return
	_upgrade.visible = not title.is_empty()
	_upgrade.add_theme_color_override("font_color", Palette.ACCENT if after != null else Palette.MUTED)
	_upgrade.text = title
	if after == null:
		return
	var previous := _mechanics(before)
	var prospective := _mechanics(after)
	for key: String in previous:
		if not prospective.has(key):
			_upgrade.text += "\nRemoves " + previous[key]
	for key: String in prospective:
		if not previous.has(key):
			_upgrade.text += "\nAdds " + prospective[key]
		elif prospective[key] != previous[key]:
			_upgrade.text += "\n%s → %s" % [previous[key], prospective[key]]
	if _upgrade.text == title:
		_upgrade.text += "\nNo change in mechanics."

func _mechanics(configuration: TowerConfiguration) -> Dictionary:
	var summary := {}
	for index in range(configuration.behaviors.size()):
		var resolved := configuration.behaviors[index]
		var stats := resolved.parameters
		var effects := resolved.behavior.effects
		var prefix := "%d/" % index
		if resolved.behavior.delivery.is_empty():
			for effect: String in effects:
				summary[prefix + effect] = _utility_description(resolved, effect)
			continue
		summary[prefix + "range"] = "Range %.2f cells" % stats.reach
		summary[prefix + "interval"] = "Interval %.2f s" % stats.interval
		if effects.has("physical"):
			summary[prefix + "impact"] = "Impact %.2f" % stats.damage
		elif resolved.control_impact:
			summary[prefix + "impact"] = "Impact %.2f" % (stats.damage * 0.58)
		if stats.radius > 0.0:
			summary[prefix + "radius"] = "%s %.2f cells" % [_radius_label(resolved.behavior.delivery), stats.radius]
		if resolved.piercing:
			summary[prefix + "piercing"] = "Pierce · Up to two more enemies along the projectile's path."
		for effect: String in effects:
			if effect != "physical":
				summary[prefix + effect] = _effect_description(effect, resolved.parameters_for(effect))
		for secondary in resolved.secondaries:
			summary[prefix + str(secondary.behavior.targeting)] = _secondary_description(secondary)
	return summary

func _secondary_description(resolved: ResolvedBehavior) -> String:
	var stats := resolved.parameters
	match resolved.behavior.targeting:
		GameplayBehavior.Targeting.IMPACT_AREA:
			return "On impact · Explosion deals %.2f physical damage within %.2f cells." % [stats.damage, stats.radius]
		GameplayBehavior.Targeting.NEARBY_ENEMIES:
			return "Spread · %.2f poison/s within %.2f cells on hitting a poisoned target." % [stats.intensity, stats.radius]
	return ""

func _show_behavior(resolved: ResolvedBehavior, standard: bool) -> void:
	var behavior := resolved.behavior
	var delivery := behavior.delivery
	if delivery.is_empty():
		_show_utility(resolved)
		return
	var modifier := behavior.modifier
	var subtype := delivery.capitalize()
	if standard:
		subtype += " · Standard"
	if not modifier.is_empty():
		subtype += " · " + modifier.capitalize()
	if resolved.piercing and modifier != "pierce":
		subtype += " · Pierce"
	_label(_tower, subtype, 14, Palette.MUTED)
	_tower.add_child(HSeparator.new())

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
		_stat(metrics, "Impact", "%.1f" % (stats.damage * 0.58))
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
		_label(_tower, "Critical hits deal ×1.8 impact.", 13, Palette.MUTED)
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
		"field": return "Leaves a field at the target for four pulses, %.2f s apart." % Combat.FIELD_INTERVAL
		"chain": return "Jumps to up to two more enemies, hitting each enemy once."
		"swarm": return "Attacks the three nearest enemies in range."
	return ""

func _effect_description(effect: String, stats: BehaviorParameters) -> String:
	var duration: float = stats.duration
	var intensity: float = stats.intensity
	match effect:
		"physical": return "Armor reduces physical impact. Frozen enemies take ×1.5 physical impact."
		"lightning": return "Lightning · %.1f damage. Wet enemies conduct up to two jumps of 45%% damage, 1.4 cells each." % stats.damage
		"poison": return "Poison · %.1f/s for %.1f s. Stacks up to %d times." % [intensity, duration, EnemyStatus.POISON_LIMIT]
		"burn": return "Burn · %.1f/s for %.1f s. Poison adds 35%% burn damage. Oil adds 60%%." % [intensity * 1.7, duration]
		"bleed": return "Bleed · %.1f/s for %.1f s. Keeps the strongest rate." % [intensity * 1.15, duration]
		"slow": return "Slow · 48%% less speed for %.1f s." % (duration * 0.85)
		"chill": return "Chill · 48%% less speed for %.1f s. A second chill freezes for %.2f s." % [duration, minf(duration * 0.4, 0.85)]
		"stun": return "Stun · Stops movement for %.2f s." % minf(duration * 0.27, 0.75)
		"wet": return "Wet · Conducts lightning for %.1f s." % duration
		"oil": return "Oil · Takes 60%% more burn damage for %.1f s." % duration
		"vulnerability": return "Vulnerability · Takes 25%% more damage for %.1f s." % duration
		"sunder": return "Sunder · Removes up to 1 armor for %.1f s." % duration
		"root": return "Root · Stops movement for %.2f s." % minf(duration, 0.9)
		"knockback": return "Knockback · Pushes enemies back %.1f cells." % minf(1.15, 0.20 + 0.13 * stats.damage)
		"pull": return "Pull · Moves enemies up to 0.7 cells along their route toward the attack center."
		"rewind": return "Warp · Teleports enemies up to 1.65 cells backward."
		"contagion": return "Contagion · For %.1f s, poison can jump at 65%% strength to an unpoisoned neighbor within 1.25 cells every 0.5 s." % duration
		"volatile": return "Volatile · If killed within %.1f s, blasts enemies within %.1f cells for %.1f damage." % [duration, Combat.DEATH_RADIUS, intensity * 2.0]
	return effect.capitalize()
