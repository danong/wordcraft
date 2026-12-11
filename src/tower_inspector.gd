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
			details.append("+%.0f%% %s" % [100.0 * configuration.support_bonuses[effect], MechanicPresentation.support_capability(effect)])
		Palette.stat_tooltip(support, "\n".join(details))
	var previous := _behaviors_by_id(baseline)
	var present := _behaviors_by_id(configuration)
	for resolved: ResolvedBehavior in configuration.behaviors:
		var prior: ResolvedBehavior = previous.get(resolved.semantic_id)
		_show_behavior(resolved, prior, baseline != null, attribution)
	if baseline != null and not attribution:
		for spec: String in previous:
			if not present.has(spec):
				_label(_tower, "− " + MechanicPresentation.behavior_title(previous[spec]), 13, Palette.DANGER)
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

func _show_behavior(resolved: ResolvedBehavior, prior: ResolvedBehavior, comparing: bool, attribution: bool) -> void:
	var effect := MechanicPresentation.behavior_effect(resolved.behavior)
	var added_behavior := comparing and prior == null
	var title := ("+ " if added_behavior else "") + MechanicPresentation.behavior_title(resolved)
	var heading := _label(_tower, title, 16, _addition_color(effect) if added_behavior else Palette.INK)
	var delivery_tip := MechanicPresentation.delivery_description(resolved.behavior.delivery)
	if resolved.behavior.hit_condition == GameplayBehavior.HitCondition.PRIMARY_ALREADY_POISONED:
		delivery_tip = "Triggers if the primary target was already poisoned."
	Palette.stat_tooltip(heading, delivery_tip)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 1)
	_tower.add_child(grid)
	var rows := MechanicPresentation.rows(resolved)
	var old := MechanicPresentation.rows(prior) if prior != null else {}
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
		var description := MechanicPresentation.stat_description(resolved, id, item[2])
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
				_label(_tower, "− " + MechanicPresentation.behavior_title(old_secondaries[spec]), 13, Palette.DANGER)


func _addition_color(effect: String) -> Color:
	var tint := Palette.effect_color(effect)
	return Palette.ACCENT if tint == Palette.INK else tint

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
