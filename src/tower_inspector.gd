extends VBoxContainer

signal close_requested
signal content_changed
signal slot_previewed(slot: int)
signal slot_exited(slot: int)
signal slot_chosen(slot: int)

const BoardWords := preload("res://src/board_words.gd")
const Palette := preload("res://src/ui_theme.gd")
const CARD_WIDTH := 320.0

var mastered := false
var highlight_score := false
var _italic := FontVariation.new()
var _heading := HBoxContainer.new()
var _scroll: ScrollContainer
var _tower: VBoxContainer
var _slots: HBoxContainer
var _preview: Label
var _upgrade_preview: Label
var _definition: TowerDefinition
var _definition_known := false
var _current: TowerConfiguration
var _draft := ""
var _terrain := LevelDefinition.Terrain.ORDINARY
var _enchantments: Array[Dictionary] = []


func content_height() -> float:
	var chrome := get_combined_minimum_size().y - _scroll.get_combined_minimum_size().y
	return chrome + _tower.get_combined_minimum_size().y

func _ready() -> void:
	_italic.base_font = Palette.BOOK
	_italic.variation_transform = Transform2D(Vector2.RIGHT, Vector2(-0.2, 1), Vector2.ZERO)
	add_theme_constant_override("separation", 8)
	add_child(_heading)
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(_scroll)
	_tower = VBoxContainer.new()
	_tower.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tower.add_theme_constant_override("separation", 6)
	_scroll.add_child(_tower)
	_slots = HBoxContainer.new()
	_slots.add_theme_constant_override("separation", 6)
	add_child(_slots)
	_tower.minimum_size_changed.connect(content_changed.emit)
	minimum_size_changed.connect(content_changed.emit)
	refresh(null, null, [])

func refresh(definition: TowerDefinition, selected: TowerInstance, words: Array[Dictionary],
		upgrade_word: String = "", slot_actions := false, upgrade_error := "", prospective: TowerConfiguration = null,
		tile := LevelDefinition.Terrain.ORDINARY, definition_known := false) -> void:
	if definition != _definition and definition != null and not Palette.still:
		_tower.create_tween().tween_property(_tower, "modulate:a", 1.0, 0.18).from(0.5)
	_definition = definition
	_definition_known = definition_known
	_enchantments = words.filter(func(item: Dictionary) -> bool:
		return selected != null and item["members"].has(selected.cell))
	_terrain = selected.terrain if selected != null else tile
	_draft = upgrade_word
	_current = selected.effective_configuration if selected != null else prospective
	for child in _slots.get_children():
		_slots.remove_child(child)
		child.queue_free()
	_slots.visible = selected != null and selected.definition.elemental_rules == null
	if _slots.visible:
		for index in range(selected.upgrades.size()):
			var upgrade := selected.upgrades[index]
			var button := Button.new()
			var ink := Palette.ACCENT if upgrade == null else Palette.WORD
			var slot := Palette.style(Palette.SURFACE, ink)
			slot.set_content_margin_all(3)
			slot.border_width_bottom = 3
			button.add_theme_font_override("font", Palette.FONT)
			button.add_theme_font_size_override("font_size", 21 if upgrade == null else 14)
			button.add_theme_color_override("font_color", ink)
			button.add_theme_color_override("font_disabled_color", Palette.MUTED)
			button.add_theme_stylebox_override("normal", slot)
			button.add_theme_stylebox_override("disabled", Palette.style(Color.TRANSPARENT, Palette.LINE))
			for state in ["hover", "pressed", "focus"]:
				var active := Palette.style(Color(ink, 0.18), ink)
				active.set_content_margin_all(3)
				active.set_border_width_all(2)
				button.add_theme_stylebox_override(state, active)
			button.text = upgrade.word if upgrade != null else "+"
			button.tooltip_text = upgrade.word if upgrade != null else "Empty slot"
			if not upgrade_word.is_empty():
				var action := "Replace " + upgrade.word if upgrade != null else "Install"
				button.tooltip_text = action + " · " + upgrade_word
			if not upgrade_word.is_empty() and not upgrade_error.is_empty():
				button.tooltip_text = upgrade_error
			button.disabled = not slot_actions or (not upgrade_word.is_empty() and not upgrade_error.is_empty())
			if not button.disabled and not upgrade_word.is_empty():
				slot.bg_color = ink
				button.add_theme_color_override("font_focus_color", Palette.SURFACE)
				button.add_theme_color_override("font_color", Palette.SURFACE)
				button.add_theme_color_override("font_hover_color", ink)
				button.add_theme_color_override("font_pressed_color", ink)
			if not button.disabled:
				button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
			button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			button.size_flags_stretch_ratio = 1.0
			button.clip_text = true
			button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			button.custom_minimum_size = Vector2(0, 54 if Palette.phone else 34)
			button.mouse_entered.connect(slot_previewed.emit.bind(index))
			button.focus_entered.connect(slot_previewed.emit.bind(index))
			button.mouse_exited.connect(slot_exited.emit.bind(index))
			button.focus_exited.connect(slot_exited.emit.bind(index))
			button.pressed.connect(slot_chosen.emit.bind(index))
			_slots.add_child(button)
	_render(_current, null, false)

func set_preview(captions: PackedStringArray, undiscovered: bool) -> void:
	_preview.visible = not captions.is_empty()
	_preview.text = "FORMS\n" + "\n".join(captions)
	if undiscovered:
		var prompt := "Construct to discover the enchantment." if _definition_known else "Undiscovered enchantment"
		_preview.text += "\n" + prompt

func set_upgrade_preview(title: String, after: TowerConfiguration) -> void:
	_render(after if after != null else _current, _current if after != null else null, false)
	_upgrade_preview.text = title
	_upgrade_preview.visible = not title.is_empty()

func highlight_upgrade(without: TowerConfiguration) -> void:
	if _draft.is_empty() and _current != null:
		_render(_current, without, true)

func _render(configuration: TowerConfiguration, baseline: TowerConfiguration, attribution: bool) -> void:
	for child in _heading.get_children():
		_heading.remove_child(child)
		child.queue_free()
	_heading.visible = _definition != null and not Palette.phone
	for child in _tower.get_children():
		_tower.remove_child(child)
		child.queue_free()
	_preview = _label(_tower, "", 13, Palette.WORD)
	_preview.hide()
	if _definition == null:
		_label(_tower, "Select a tower or compose a word.", 15, Palette.MUTED)
		return
	var header := _heading
	if Palette.phone:
		header = HBoxContainer.new()
		_tower.add_child(header)
	var tint := Palette.tower_color(_definition) if configuration != null else Palette.INK
	var title := _label(header, _definition.entry.word, 27, tint)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var score := _label(header, "%d pts" % _definition.entry.score, 14, Palette.MUTED)
	if highlight_score:
		score.add_theme_color_override("font_color", Palette.INK)
		score.add_theme_stylebox_override("normal", Palette.wash(0.4))
	if not Palette.phone:
		var close := Palette.button(header, "×", close_requested.emit)
		close.tooltip_text = "Close"
		close.custom_minimum_size.x = 32
		close.add_theme_font_size_override("font_size", 20)
		var available := CARD_WIDTH - score.get_combined_minimum_size().x - 48
		var width := title.get_combined_minimum_size().x
		if width > available:
			title.add_theme_font_size_override("font_size", floori(27 * available / width))
	if _definition.elemental_rules != null:
		var gloss: String = GameSession.ElementRules.definitions.get(_definition.entry.word, "")
		if not gloss.is_empty():
			var meaning := _label(_tower, gloss, 14, Palette.MUTED)
			meaning.add_theme_font_override("font", _italic)
			meaning.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			meaning.max_lines_visible = 3
			meaning.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		if _definition_known or _current != null:
			var reason: String = GameSession.ElementRules.reasons.get(_definition.entry.word, "")
			if not reason.is_empty():
				var chain := _label(_tower, reason, 14, Palette.WORD)
				chain.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	elif configuration != null and not _definition.entry.senses.is_empty():
		title.mouse_filter = Control.MOUSE_FILTER_PASS
		title.tooltip_text = _definition.entry.senses[_definition.entry.selected_sense]
	_tower.add_child(HSeparator.new())
	_tower.move_child(_preview, -1)
	_upgrade_preview = _label(_tower, "", 13, Palette.WORD)
	_upgrade_preview.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_upgrade_preview.hide()
	if configuration == null:
		if _terrain in LevelDefinition.ENHANCEMENTS:
			_label(_tower, "Terrain · " + LevelDefinition.terrain_label(_terrain), 13, Palette.MUTED)
		if mastered:
			var shape := GameSession.ElementRules.delivery_for(_definition.entry.word)
			var rule: String = GameSession.ElementRules.SPELLING[shape]
			_label(_tower, shape.capitalize() + " · " + rule, 14, Palette.WORD)
		if not _definition_known:
			_label(_tower, "Build to reveal.", 14, Palette.MUTED)
		return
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
	var influence := configuration.influence
	if influence and influence.radius > 0:
		var bonus := ElementalInfluence.describe(influence.element, influence.strength)
		_label(_tower, "Influence · %.1f range · %s" % [influence.radius, bonus], 13, Palette.ACCENT)
	if influence:
		for key in configuration.support_bonuses:
			var bonus := ElementalInfluence.describe(key, configuration.support_bonuses[key])
			_label(_tower, "%s · %s" % [key.capitalize(), bonus], 13, Palette.MUTED)
	elif not configuration.support_bonuses.is_empty():
		var support := _label(_tower, "Incoming support", 13, Palette.ACCENT)
		var details := PackedStringArray()
		for effect in configuration.support_bonuses:
			details.append("+%.0f%% %s" % [100.0 * configuration.support_bonuses[effect], MechanicPresentation.support_capability(effect)])
		Palette.stat_tooltip(support, "\n".join(details))
	var previous: Array[ResolvedBehavior] = []
	if baseline != null:
		previous = baseline.behaviors
	_show_behaviors(configuration.behaviors, previous, baseline != null, attribution)
	if not _enchantments.is_empty():
		_tower.add_child(HSeparator.new())
		for word: Dictionary in _enchantments:
			var label := _label(_tower, "Word · " + BoardWords.describe(word), 13, Palette.WORD)
			if word.has("upgrade") and word.get("identity") == null:
				Palette.stat_tooltip(label, "Full contribution\n" + "\n".join(MechanicPresentation.upgrade_lines(word.upgrade)))

func _show_behaviors(current: Array[ResolvedBehavior], previous: Array[ResolvedBehavior],
		comparing: bool, attribution: bool) -> void:
	var retained: Array[int] = []
	var number := 0
	for resolved in current:
		number += 1
		var index := resolved.retained_from(previous)
		if index >= 0:
			retained.append(index)
		_show_behavior(resolved, previous[index] if index >= 0 else null, comparing, attribution, number)
	if comparing and not attribution:
		for index in previous.size():
			if index not in retained:
				_label(_tower, "− " + MechanicPresentation.behavior_title(previous[index]), 13, Palette.DANGER)

func _show_behavior(resolved: ResolvedBehavior, prior: ResolvedBehavior, comparing: bool, attribution: bool, number: int) -> void:
	var effect := MechanicPresentation.behavior_effect(resolved.behavior)
	if not resolved.behavior.element.is_empty():
		var attack := resolved.behavior
		var shape := "Blast" if attack.delivery == "pulse" else attack.delivery.capitalize()
		var stats := resolved.parameters
		var base := _definition.behaviors[0]
		if base.element != attack.element or base.affinity != attack.affinity:
			var original := GameSession.ElementRules.affinity_label(base.element, base.affinity)
			_label(_tower, "Base · " + original, 13, Palette.MUTED)
		if not attack.special.is_empty():
			_label(_tower, attack.special, 18, Palette.ACCENT)
		var current := GameSession.ElementRules.affinity_label(attack.element, attack.affinity)
		_label(_tower, current + " · " + shape, 16, Palette.INK)
		_label(_tower, "%.1f dmg · %.2fs · %.1f range" % [
			stats.damage if attack.element == "physical" else stats.damage * 0.78,
			stats.interval, stats.reach], 14, Palette.WORD)
		return
	var added_behavior := comparing and prior == null
	var title := ("+ " if added_behavior else "") + MechanicPresentation.behavior_title(resolved)
	var heading := _label(_tower, title if added_behavior else "%d.  %s" % [number, title], 16, _addition_color(effect) if added_behavior else Palette.INK)
	heading.add_theme_font_override("font", Palette.DISPLAY)
	if added_behavior:
		Palette.highlight(heading, Palette.behavior_color(resolved.behavior))
	else:
		heading.add_theme_color_override("font_color", Palette.behavior_color(resolved.behavior))
	var delivery_tip := MechanicPresentation.delivery_description(resolved.behavior.delivery)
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
		value.add_theme_font_override("font", Palette.FONT)
		value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		if color != Palette.INK and not added_behavior:
			Palette.highlight(value, Palette.effect_color(item[2] if not item[2].is_empty() else effect))
		value.draw.connect(func() -> void:
			var span := value.get_theme_font("font").get_string_size(value.text, HORIZONTAL_ALIGNMENT_LEFT, -1, value.get_theme_font_size("font_size"))
			var width := Palette.FONT.get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
			var start := label.position.x + width + 6 - value.position.x
			for x in range(roundi(start), int(value.size.x - span.x - 6), 6):
				value.draw_rect(Rect2(x, floorf(value.size.y * 0.68), 2, 1), Palette.LINE))
		value.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var description := MechanicPresentation.stat_description(resolved, id, item[2])
		Palette.stat_tooltip(label, description)
		if not description.is_empty():
			value.mouse_filter = Control.MOUSE_FILTER_PASS
			value.tooltip_text = description
			if Palette.phone:
				value.gui_input.connect(Palette.show_explanation.bind(value))
	if comparing and prior != null and not attribution:
		for id: String in old:
			if not rows.has(id):
				_label(grid, "  − " + old[id][3], 13, Palette.DANGER)
				_label(grid, "Removed", 13, Palette.DANGER)
	var old_secondaries: Array[ResolvedBehavior] = []
	if prior != null:
		old_secondaries = prior.secondaries
	_show_behaviors(resolved.secondaries, old_secondaries, comparing, attribution)


func _addition_color(effect: String) -> Color:
	var tint := Palette.effect_color(effect)
	return Palette.ACCENT if tint == Palette.INK else tint

func _label(parent: Container, value: String, font_size: int, tint: Color) -> Label:
	var label := Palette.label(value, font_size, tint)
	label.autowrap_mode = TextServer.AUTOWRAP_OFF
	parent.add_child(label)
	return label
