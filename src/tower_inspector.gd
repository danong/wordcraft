extends VBoxContainer

signal slot_previewed(slot: int)
signal slot_exited(slot: int)
signal slot_chosen(slot: int)

const BoardWords := preload("res://src/board_words.gd")
const Palette := preload("res://src/ui_theme.gd")

var _scroll: ScrollContainer
var _tower: VBoxContainer
var _slots: HBoxContainer
var _preview: Label
var _definition: TowerDefinition
var _selected: TowerInstance
var _current: TowerConfiguration
var _draft := ""
var _terrain := LevelDefinition.Terrain.ORDINARY
var _enchantments: Array[Dictionary] = []

func _ready() -> void:
	add_theme_constant_override("separation", 8)
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(_scroll)
	_tower = VBoxContainer.new()
	_tower.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tower.add_theme_constant_override("separation", 6)
	_scroll.add_child(_tower)
	_preview = _label(_tower, "", 13, Palette.WORD)
	_slots = HBoxContainer.new()
	_slots.add_theme_constant_override("separation", 6)
	add_child(_slots)
	refresh(null, null, [])

func refresh(definition: TowerDefinition, selected: TowerInstance, words: Array[Dictionary],
		upgrade_word: String = "", slot_actions := false, upgrade_error := "", prospective: TowerConfiguration = null,
		tile := LevelDefinition.Terrain.ORDINARY) -> void:
	_definition = definition
	_selected = selected
	_enchantments = words.filter(func(item: Dictionary) -> bool:
		return selected != null and item["members"].has(selected.cell))
	_terrain = selected.terrain if selected != null else (tile if prospective != null else LevelDefinition.Terrain.ORDINARY)
	_draft = upgrade_word
	_current = selected.effective_configuration if selected != null else prospective
	if _current == null and definition != null:
		_current = TowerConfiguration.resolve(definition, {})
	for child in _slots.get_children():
		_slots.remove_child(child)
		child.queue_free()
	_slots.visible = selected != null
	if selected != null:
		for index in range(selected.upgrades.size()):
			var upgrade := selected.upgrades[index]
			var button := Button.new()
			button.text = upgrade.word if upgrade != null else "+"
			button.tooltip_text = upgrade.word if upgrade != null else "Empty slot"
			if not upgrade_word.is_empty() and not upgrade_error.is_empty():
				button.tooltip_text = upgrade_error
			button.disabled = not slot_actions or (not upgrade_word.is_empty() and not upgrade_error.is_empty())
			button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			button.size_flags_stretch_ratio = 1.0
			button.clip_text = true
			button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			button.custom_minimum_size = Vector2(0, 34)
			button.mouse_entered.connect(slot_previewed.emit.bind(index))
			button.focus_entered.connect(slot_previewed.emit.bind(index))
			button.mouse_exited.connect(slot_exited.emit.bind(index))
			button.focus_exited.connect(slot_exited.emit.bind(index))
			button.pressed.connect(slot_chosen.emit.bind(index))
			_slots.add_child(button)
	_render(_current, null, false)

func set_preview(words: Array[Dictionary]) -> void:
	_preview.visible = not words.is_empty()
	_preview.text = "FORMS\n" + _word_summaries(words)

func set_upgrade_preview(_title: String, before: TowerConfiguration, after: TowerConfiguration, _interpretation := "") -> void:
	if after != null:
		_render(after, before, false)
	else:
		_render(_current, null, false)

func highlight_upgrade(without: TowerConfiguration) -> void:
	if _draft.is_empty() and _current != null:
		_render(_current, without, true)

func _render(configuration: TowerConfiguration, baseline: TowerConfiguration, attribution: bool) -> void:
	for child in _tower.get_children():
		_tower.remove_child(child)
		child.queue_free()
	_preview = _label(_tower, "", 13, Palette.WORD)
	_preview.hide()
	if configuration == null or _definition == null:
		_label(_tower, "Select a tower or compose a word.", 15, Palette.MUTED)
		return
	var header := HBoxContainer.new()
	_tower.add_child(header)
	var title := _label(header, _definition.entry.word, 23, Palette.tower_color(_definition))
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if not _definition.entry.senses.is_empty():
		title.mouse_filter = Control.MOUSE_FILTER_PASS
		title.tooltip_text = _definition.entry.senses[_definition.entry.selected_sense]
	_label(header, "%d pts" % _definition.entry.score, 14, Palette.MUTED)
	_tower.add_child(HSeparator.new())
	if _terrain in LevelDefinition.ENHANCEMENTS:
		var caption := LevelDefinition.terrain_label(_terrain)
		var suffix := "" if configuration.terrain_applied else " · no stat change"
		var terrain := _label(_tower, "Terrain · " + caption + suffix, 13,
			Palette.WORD if configuration.terrain_applied else Palette.MUTED)
		Palette.stat_tooltip(terrain, {
			LevelDefinition.Terrain.DMG: "Doubles damage dealt by damaging effects.",
			LevelDefinition.Terrain.BURN: "Doubles burn damage per second.",
			LevelDefinition.Terrain.PSN: "Doubles poison damage per second.",
			LevelDefinition.Terrain.RNG: "Doubles attack reach.",
			LevelDefinition.Terrain.SPD: "Doubles attack frequency, up to the interval cap.",
			LevelDefinition.Terrain.GOLD: "Doubles coins per payout.",
		}[_terrain])
	if not configuration.support_bonuses.is_empty():
		var support := _label(_tower, "Incoming support", 13, Palette.ACCENT)
		var details := PackedStringArray()
		for effect in configuration.support_bonuses:
			details.append("+%.0f%% %s" % [100.0 * configuration.support_bonuses[effect], _support_capability(effect)])
		Palette.stat_tooltip(support, "\n".join(details))
	var previous := _behaviors_by_id(baseline)
	var present := _behaviors_by_id(configuration)
	for resolved: ResolvedBehavior in configuration.behaviors:
		var prior: ResolvedBehavior = previous.get(resolved.semantic_id)
		_show_behavior(resolved, prior, baseline != null, attribution)
	if baseline != null and not attribution:
		for spec: String in previous:
			if not present.has(spec):
				_label(_tower, "− " + _behavior_title(previous[spec]), 13, Palette.DANGER)
	if not _enchantments.is_empty():
		_tower.add_child(HSeparator.new())
		for word: Dictionary in _enchantments:
			_label(_tower, "Word · " + BoardWords.describe(word), 13, Palette.WORD)

func _behaviors_by_id(configuration: TowerConfiguration) -> Dictionary:
	var result := {}
	if configuration != null:
		for resolved: ResolvedBehavior in configuration.behaviors:
			result[resolved.semantic_id] = resolved
	return result

func _behavior_title(resolved: ResolvedBehavior) -> String:
	var behavior := resolved.behavior
	var effect := Palette.behavior_effect(behavior)
	if effect == "coins":
		return "Nearby death income" if behavior.targeting == GameplayBehavior.Targeting.NEARBY_DEATH else "Income"
	var names := {"physical": "Physical", "burn": "Burning", "poison": "Poison", "lightning": "Lightning", "damage_boost": "Damage", "attack_rate": "Attack rate", "range_boost": "Range", "behavior_rate": "Tempo"}
	var name: String = names.get(effect, effect.capitalize())
	if not behavior.delivery.is_empty():
		return name + " " + behavior.delivery
	match behavior.targeting:
		GameplayBehavior.Targeting.NEARBY_ALLIES: return name + " support"
		GameplayBehavior.Targeting.IMPACT_AREA: return name + " splash"
		GameplayBehavior.Targeting.HIT_TARGET: return name + " on hit"
		GameplayBehavior.Targeting.NEARBY_ENEMIES: return name + " spread on hit"
	return name

# Rows use effect or parameter identifiers and carry their display captions separately.
func _rows(resolved: ResolvedBehavior) -> Dictionary:
	var rows := {}
	var behavior := resolved.behavior
	var p := resolved.parameters
	var effects := behavior.effects
	if effects.has("physical") or resolved.control_impact:
		var damage: float = p.damage * (EffectResolution.CONTROL_DAMAGE_FACTOR if resolved.control_impact and not effects.has("physical") else 1.0)
		rows["physical"] = ["%.1f" % damage, [damage], "physical", "Damage"]
	for effect: String in effects:
		if effect == "physical":
			continue
		var s := resolved.parameters_for(effect)
		var caption := effect.capitalize()
		var value := ""
		var numbers: Array = []
		match effect:
			"burn", "poison", "bleed":
				var rate: float = s.intensity * (EffectResolution.BURN_RATE_FACTOR if effect == "burn" else (EffectResolution.BLEED_RATE_FACTOR if effect == "bleed" else 1.0))
				caption = effect.capitalize()
				value = "%.1f/s × %.1fs" % [rate, s.duration]
				numbers = [rate, s.duration]
			"lightning":
				caption = "Lightning"
				value = "%.1f" % s.damage
				numbers = [s.damage]
			"coins":
				caption = "Coins"
				var timing := ""
				match behavior.trigger:
					GameplayBehavior.Trigger.ON_ATTACK: timing = "/attack"
					GameplayBehavior.Trigger.ON_KILL: timing = "/death" if behavior.targeting == GameplayBehavior.Targeting.NEARBY_DEATH else "/kill"
					GameplayBehavior.Trigger.ON_WAVE_CLEAR: timing = "/wave"
				value = "%s%s" % [String.num(s.coin_amount, 2), timing]
				numbers = [s.coin_amount]
			"damage_boost", "attack_rate", "range_boost", "behavior_rate":
				caption = _support_capability(effect).capitalize()
				value = "+%.0f%%" % (s.intensity * 100.0)
				numbers = [s.intensity]
			"slow", "chill":
				var duration: float = s.duration * (EffectResolution.SLOW_DURATION_FACTOR if effect == "slow" else 1.0)
				value = "%.0f%% × %.1fs" % [EnemyStatus.SLOW_SPEED_PENALTY * 100.0, duration]
				numbers = [EnemyStatus.SLOW_SPEED_PENALTY, duration]
			"volatile":
				value = "%.1f × %.1fs" % [s.intensity * EffectResolution.VOLATILE_DAMAGE_FACTOR, s.duration]
				numbers = [s.intensity * EffectResolution.VOLATILE_DAMAGE_FACTOR, s.duration]
			"knockback":
				value = "%.1f cells" % EffectResolution.knockback_distance(p.damage * resolved.displacement_damage_scale)
				numbers = [EffectResolution.knockback_distance(p.damage * resolved.displacement_damage_scale)]
			"pull":
				value = "%.1f cells" % EffectResolution.PULL_DISTANCE
				numbers = [EffectResolution.PULL_DISTANCE]
			"rewind":
				value = "%.1fs" % EffectResolution.REWIND_SECONDS
				numbers = [EffectResolution.REWIND_SECONDS]
			_:
				var duration: float = s.duration
				if effect == "slow": duration *= EffectResolution.SLOW_DURATION_FACTOR
				if effect == "stun": duration = EffectResolution.stun_duration(duration)
				if effect == "root": duration = minf(duration, EffectResolution.ROOT_DURATION_LIMIT)
				value = "%.1fs" % duration
				numbers = [duration]
		rows[effect] = [value, numbers, effect, caption]
	if not behavior.delivery.is_empty():
		rows["range"] = ["%.1f" % p.reach, [p.reach], "", "Range"]
	if p.radius > 0.0:
		rows["radius"] = ["%.1f" % p.radius, [p.radius], "", _radius_label(behavior.delivery) if not behavior.delivery.is_empty() else "Radius"]
	if behavior.trigger == GameplayBehavior.Trigger.PERIODIC:
		rows["interval"] = ["%.1fs" % p.interval, [p.interval], "", "Interval"]
	if p.critical > 0.0 and effects.has("physical"):
		rows["critical"] = ["%.0f%%" % (p.critical * 100.0), [p.critical], "", "Critical"]
	if resolved.piercing:
		rows["pierce"] = ["+2 targets", [2.0], "", "Pierce"]
	return rows

func _show_behavior(resolved: ResolvedBehavior, prior: ResolvedBehavior, comparing: bool, attribution: bool) -> void:
	var effect := Palette.behavior_effect(resolved.behavior)
	var added_behavior := comparing and prior == null
	var title := ("+ " if added_behavior else "") + _behavior_title(resolved)
	var heading := _label(_tower, title, 16, _addition_color(effect) if added_behavior else Palette.INK)
	var delivery_tip := _delivery_description(resolved.behavior.delivery)
	if resolved.behavior.hit_condition == GameplayBehavior.HitCondition.PRIMARY_ALREADY_POISONED:
		delivery_tip = "Triggers if the primary target was already poisoned."
	Palette.stat_tooltip(heading, delivery_tip)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 1)
	_tower.add_child(grid)
	var rows := _rows(resolved)
	var old := _rows(prior) if prior != null else {}
	for id: String in rows:
		var item: Array = rows[id]
		var color := Palette.INK
		var display: String = item[0]
		var added_row := comparing and not old.has(id)
		if added_row:
			color = _addition_color(item[2] if not item[2].is_empty() else effect)
		elif comparing:
			var current_values: Array = item[1]
			var old_values: Array = old[id][1]
			for index in mini(current_values.size(), old_values.size()):
				if not is_equal_approx(current_values[index], old_values[index]):
					color = Palette.ACCENT if attribution or current_values[index] > old_values[index] else Palette.DANGER
					if not attribution and old[id][0] != display:
						display = "%s → %s" % [old[id][0], display]
					break
		var prefix := "  + " if added_row and not added_behavior else "  "
		var label := _label(grid, prefix + item[3], 14, color if added_row else Palette.MUTED)
		var value := _label(grid, display, 13 if display.contains(" → ") else 14, color)
		value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		value.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var description := _stat_description(resolved, id, item[2])
		Palette.stat_tooltip(label, description)
		if not description.is_empty():
			value.mouse_filter = Control.MOUSE_FILTER_PASS
			value.tooltip_text = description
	if comparing and prior != null and not attribution:
		for id: String in old:
			if not rows.has(id):
				_label(grid, "  − " + old[id][3], 13, Palette.DANGER)
				_label(grid, "Removed", 13, Palette.DANGER)
	var old_secondaries := {}
	if prior != null:
		for secondary: ResolvedBehavior in prior.secondaries:
			old_secondaries[secondary.semantic_id] = secondary
	var new_secondaries := {}
	for secondary: ResolvedBehavior in resolved.secondaries:
		new_secondaries[secondary.semantic_id] = secondary
		_show_behavior(secondary, old_secondaries.get(secondary.semantic_id), comparing, attribution)
	if comparing and not attribution:
		for spec: String in old_secondaries:
			if not new_secondaries.has(spec):
				_label(_tower, "− " + _behavior_title(old_secondaries[spec]), 13, Palette.DANGER)


func _addition_color(effect: String) -> Color:
	var tint := Palette.effect_color(effect)
	return Palette.ACCENT if tint == Palette.INK else tint

func _stat_description(resolved: ResolvedBehavior, id: String, effect: String) -> String:
	var behavior := resolved.behavior
	var parameters := resolved.parameters
	match id:
		"range":
			return "Hits enemies within %.2f cells of the tower." % parameters.reach if behavior.delivery == "aura" \
				else "Targets enemies within %.2f cells of the tower." % parameters.reach
		"radius":
			match behavior.delivery:
				"chain": return "Each jump can reach %.2f cells from its previous target." % parameters.radius
				"pulse", "field": return "Affects enemies within %.2f cells of the impact point." % parameters.radius
			match behavior.targeting:
				GameplayBehavior.Targeting.NEARBY_ALLIES: return "Supports other towers within %.2f cells." % parameters.radius
				GameplayBehavior.Targeting.NEARBY_DEATH: return "Pays for deaths within %.2f cells of the tower." % parameters.radius
				GameplayBehavior.Targeting.IMPACT_AREA: return "Affects enemies within %.2f cells of the primary hit." % parameters.radius
			return "Area extends %.2f cells from its center." % parameters.radius
		"interval":
			return "%.2f seconds between periodic activations during combat." % parameters.interval
		"critical":
			return "%.1f%% chance per attack to multiply physical impact by %.2f." % [
				parameters.critical * 100.0, BehaviorExecution.CRITICAL_FACTOR]
		"pierce":
			return "The projectile can hit up to two additional enemies behind its target."
	if effect == "coins" or not _support_capability(effect).is_empty():
		return _utility_description(resolved, effect)
	return _effect_description(effect, resolved.parameters_for(effect),
		parameters.damage * resolved.displacement_damage_scale)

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

func _label(parent: Container, value: String, font_size: int, tint: Color) -> Label:
	var label := Palette.label(value, font_size, tint)
	label.autowrap_mode = TextServer.AUTOWRAP_OFF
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

func _effect_description(effect: String, stats: BehaviorParameters, displacement_damage: float = NAN) -> String:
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
		"knockback": return "Knockback · Pushes enemies back %.1f cells." % EffectResolution.knockback_distance(displacement_damage)
		"pull": return "Pull · Moves enemies up to %.1f cells along their route toward the attack center." % EffectResolution.PULL_DISTANCE
		"rewind": return "Rewind · Moves enemies back %.2f s at their normal speed, even when rooted." % EffectResolution.REWIND_SECONDS
		"contagion": return "Contagion · For %.1f s, poison can jump at %.0f%% strength to an unpoisoned neighbor within %.2f cells every %.1f s." % [
			duration, EnemyStatus.CONTAGION_INTENSITY_FACTOR * 100.0, EnemyStatus.CONTAGION_RADIUS, EnemyStatus.CONTAGION_INTERVAL]
		"volatile": return "Volatile · If killed within %.1f s, blasts enemies within %.1f cells for %.1f damage." % [duration, Combat.DEATH_RADIUS, intensity * EffectResolution.VOLATILE_DAMAGE_FACTOR]
	return effect.capitalize()
