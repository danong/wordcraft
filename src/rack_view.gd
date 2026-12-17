extends VBoxContainer

signal composition_changed
signal unavailable_letter(letter: String)
signal wildcard_requested(index: int)
signal expansion_requested

const Session := preload("res://src/session.gd")
const UI := preload("res://src/ui_theme.gd")

var candidate: String:
	get:
		var word := ""
		for index: int in _pulled:
			word += _assigned.get(index, _session.rack[index])
		return word

var sell_slot := CenterContainer.new()
var _session: Session
var _assigned := {}
var _pulled: Array[int] = []
var _order: Array[int] = []
var _rack_snapshot := ""
var _shuffle_rng := RandomNumberGenerator.new()
var _rack_title: Label
var _shuffle_button: Button
var _expand_button: Button
var _tiles: HFlowContainer
var _draft: HFlowContainer
var _composition := HBoxContainer.new()
var _feedback: Label

func _ready() -> void:
	add_theme_constant_override("separation", 5)
	var header := HBoxContainer.new()
	add_child(header)
	_rack_title = UI.label("", 14, UI.MUTED)
	_rack_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(_rack_title)
	_expand_button = Button.new()
	_expand_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_expand_button.pressed.connect(expansion_requested.emit)
	header.add_child(_expand_button)
	_shuffle_button = Button.new()
	_shuffle_button.text = "Shuffle"
	_shuffle_button.tooltip_text = "Shuffle tiles"
	_shuffle_button.pressed.connect(_shuffle)
	header.add_child(_shuffle_button)

	_tiles = _tile_row()
	_tiles.draw.connect(func() -> void:
		var well := Rect2(Vector2.ZERO, _tiles.size).grow(4)
		_tiles.draw_rect(well, Color("#d9cfb9"))
		_tiles.draw_line(well.position, Vector2(well.end.x, well.position.y), Color(UI.INK, 0.3), 2)
		_tiles.draw_line(Vector2(well.position.x, well.end.y), well.end, UI.SURFACE, 2))

	sell_slot.visible = false
	add_child(sell_slot)
	var composition := _composition
	composition.add_theme_constant_override("separation", 12)
	composition.custom_minimum_size.y = 48 if UI.phone else 34
	add_child(composition)
	_draft = _tile_row()
	composition.add_child(_draft)
	composition.draw.connect(func() -> void:
		if not UI.phone and _session and _session.can_build() and _session.level.balance.elemental:
			var y := composition.size.y - 1
			composition.draw_line(Vector2(0,y), Vector2(composition.size.x,y), UI.LINE)
			if candidate.is_empty():
				composition.draw_line(Vector2(4,y-23), Vector2(4,y-4), UI.ACCENT, 1.5))
	composition_changed.connect(composition.queue_redraw)
	_feedback = UI.label("", 13, UI.MUTED)
	_feedback.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_feedback.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	composition.add_child(_feedback)
	if UI.phone:
		_tiles.alignment = FlowContainer.ALIGNMENT_CENTER
		_expand_button.custom_minimum_size.y = 48
		_shuffle_button.custom_minimum_size.y = 48
	add_child(_tiles)
	refresh()

func setup(session: Session) -> void:
	_session = session
	_pulled.clear()
	_assigned.clear()
	_order.clear()
	_rack_snapshot = ""
	refresh()

func ink_sources(sale := false) -> PackedVector2Array:
	var points := PackedVector2Array()
	for i in _order.size():
		var draft_index := _pulled.find(_order[i])
		if sale and draft_index < 0:
			continue
		var tile := (_draft.get_child(draft_index) if draft_index >= 0
			else _tiles.get_child(i)) as Control
		points.append(tile.get_global_rect().get_center())
	return points

func tile_order() -> Array[int]:
	return _order.duplicate()

func accept_swap() -> void:
	# A swap replaces one letter in place. Keep the player's shuffled display order.
	_rack_snapshot = _session.rack
	clear_draft()

func impress(index: int) -> void:
	if UI.still or not _order.has(index):
		return
	var tile := _tiles.get_child(_order.find(index)) as Button
	tile.pivot_offset = tile.custom_minimum_size / 2
	tile.create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN).tween_property(tile, "scale", Vector2.ONE, 0.2).from(Vector2.ONE * 1.45)

func clear_draft() -> void:
	_pulled.clear()
	_assigned.clear()

func compose(event: InputEventKey) -> void:
	if not _session.can_build() or not event.pressed or event.echo:
		return
	if event.ctrl_pressed or event.alt_pressed or event.meta_pressed:
		return
	match event.keycode:
		KEY_BACKSPACE:
			if not _pulled.is_empty():
				_assigned.erase(_pulled.pop_back())
		_:
			var code := event.unicode
			if not ((code >= 65 and code <= 90) or (code >= 97 and code <= 122)):
				return
			var letter := String.chr(code).to_upper()
			for index: int in _order:
				if _session.rack[index] == letter and not _pulled.has(index):
					_pull(index)
					get_viewport().set_input_as_handled()
					return
			for index: int in _order:
				if _session.rack[index] == "?" and not _pulled.has(index):
					assign_wildcard(index, letter)
					get_viewport().set_input_as_handled()
					return
			unavailable_letter.emit(letter)
			get_viewport().set_input_as_handled()
			return
	get_viewport().set_input_as_handled()
	_composition_updated()

func refresh() -> void:
	if not is_node_ready() or _session == null:
		return
	if _rack_snapshot != _session.rack:
		var start := _order.size()
		if not _session.rack.begins_with(_rack_snapshot):
			_order.clear()
			start = 0
		_rack_snapshot = _session.rack
		for index: int in range(start, _rack_snapshot.length()):
			_order.append(index)
	_composition.queue_redraw()
	var build := _session.can_build()
	var available := _order.size() - _pulled.size()
	_rack_title.text = "RACK  %02d/%02d" % [available, _session.rack_capacity]
	if build and _session.level.balance.fee:
		var price := _session.construction_cost()
		var remaining := _session.free_constructions()
		var dots := "● ".repeat(remaining) if remaining <= 5 else str(remaining)
		_rack_title.text += "    BUILD  " + (dots if remaining else "%d coin" % price + ("" if price == 1 else "s"))
		_rack_title.tooltip_text = "Free builds remaining: %d. Extra towers cost %d. Upgrades use letters only." % [remaining, _session.level.balance.fee]
		if _session.level.balance.elemental:
			_rack_title.tooltip_text = ""
			_rack_title.text = _rack_title.text.replace("coins", "Ink").replace("coin", "Ink")
		_rack_title.add_theme_color_override("font_color", UI.DANGER if price > _session.coins else UI.WORD)
	else:
		_rack_title.tooltip_text = ""
		_rack_title.add_theme_color_override("font_color", UI.MUTED)
	_update_expansion(build)
	_shuffle_button.disabled = not build or available < 2
	_clear_row(_tiles)
	for index: int in _order:
		var reserved := _pulled.has(index)
		_tiles.add_child(_tile(_rack_snapshot[index], UI.INK, not build or reserved, reserved, _pull.bind(index)))
	for index: int in range(_order.size(), _session.rack_capacity):
		_tiles.add_child(_tile("", UI.INK, true, true, Callable()))

	var word := candidate
	var error := _session.word_error(word)
	var ready := build and error.is_empty()
	var tint := UI.ACCENT if ready else UI.INK
	_clear_row(_draft)
	for index: int in range(_pulled.size()):
		_draft.add_child(_tile(word[index], tint, not build, false, _return_tile.bind(index), true))
	var pitch := 55.0 if UI.phone else 41.0
	_draft.custom_minimum_size.x = clampf(_pulled.size() * pitch - 5.0, 0.0, 405.0 if UI.phone else 480.0)
	_draft.visible = not word.is_empty()
	_feedback.add_theme_color_override("font_color", UI.ACCENT if ready else UI.MUTED)
	if not build:
		_feedback.text = ""
	elif word.is_empty():
		_feedback.text = ""
	elif ready:
		_feedback.text = "%d pts" % Session.score(word)
	else:
		_feedback.text = "Unknown word" if UI.phone and error.begins_with("Not in") else error
		if word.length() >= 3:
			_feedback.add_theme_color_override("font_color", UI.DANGER)

func _update_expansion(build: bool) -> void:
	var cost := _session.expansion_cost()
	_expand_button.text = ("Expand · %d Ink" if _session.level.balance.elemental
		else "Expand · %d coins") % cost
	_expand_button.disabled = not _session.can_expand_rack()
	_expand_button.tooltip_text = "+1 rack slot"
	if _session.rack_at_capacity_limit():
		_expand_button.text = "Rack full size"
		_expand_button.tooltip_text = "Rack full"
	elif not build:
		_expand_button.tooltip_text = "Between waves only"
	elif _session.coins < cost:
		_expand_button.tooltip_text = "Need %d more coins" % (cost - _session.coins)

func _tile_row() -> HFlowContainer:
	var row := HFlowContainer.new()
	row.add_theme_constant_override("h_separation", 5)
	row.add_theme_constant_override("v_separation", 5)
	return row

func _clear_row(row: Container) -> void:
	for child: Node in row.get_children():
		row.remove_child(child)
		child.queue_free()

func _tile(letter: String, tint: Color, locked: bool, reserved: bool, callback: Callable, draft := false) -> Button:
	var tile := Button.new()
	tile.custom_minimum_size = Vector2(36, 34)
	if UI.phone:
		if _session.rack_capacity > 10:
			tile.custom_minimum_size = Vector2(46, 40) if draft else Vector2(56, 46)
		else:
			tile.custom_minimum_size = Vector2(50, 48) if draft else Vector2(92, 58)
	tile.text = "" if reserved else letter
	tile.add_theme_font_override("font", UI.DISPLAY)
	tile.add_theme_font_size_override("font_size", 19)
	tile.add_theme_color_override("font_color", tint)
	tile.add_theme_color_override("font_hover_color", tint)
	tile.add_theme_color_override("font_pressed_color", tint)
	tile.add_theme_color_override("font_disabled_color", UI.MUTED)
	var face := UI.style(UI.SURFACE if tint == UI.INK else UI.WASH, UI.GRID if tint == UI.INK else tint)
	var states := {
		"normal": face,
		"hover": UI.style(UI.WASH, tint),
		"pressed": UI.style(UI.BG, UI.ACCENT),
		"disabled": UI.style(UI.BG, UI.LINE),
	}
	# Keep wide serif glyphs inside the same 36 px slot in every state.
	for state: String in states:
		var box: StyleBoxFlat = states[state]
		box.set_content_margin_all(3)
		box.set_corner_radius_all(2)
		box.border_width_bottom = 1 if state in ["pressed", "disabled"] else 4
		if reserved:
			box.bg_color = Color.TRANSPARENT
			box.set_border_width_all(0)

		elif state in ["normal", "hover"]:
			box.shadow_size = 3 if state == "hover" else 2
			box.shadow_offset = Vector2(1, 2)
			box.shadow_color = Color(UI.INK, 0.24)
		tile.add_theme_stylebox_override(state, box)
	tile.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	tile.disabled = locked
	if not locked and not UI.still and not UI.phone:
		tile.mouse_entered.connect(func() -> void: tile.pivot_offset = tile.size / 2; tile.create_tween().tween_property(tile, "scale", Vector2.ONE * 1.12, 0.12))
		tile.mouse_exited.connect(func() -> void: tile.create_tween().tween_property(tile, "scale", Vector2.ONE, 0.12))
	if callback.is_valid():
		tile.pressed.connect(callback)
	if letter == "?":
		tile.tooltip_text = "Choose any letter"
	elif not reserved:
		var points := int(Session.POINTS[letter])
		tile.tooltip_text = "%s · %d %s" % [letter, points, "point" if points == 1 else "points"]
		var value := UI.label(str(points), 9, UI.MUTED)
		value.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tile.add_child(value)
		value.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
		value.offset_left = -9
		value.offset_top = -13
		value.offset_right = -2
		value.offset_bottom = -1
	return tile

func _pull(index: int) -> void:
	if _session.rack[index] == "?":
		wildcard_requested.emit(index)
		return
	_pulled.append(index)
	_composition_updated()

func assign_wildcard(index: int, letter: String) -> void:
	for other in _order:
		if _session.rack[other] == letter and other not in _pulled:
			_pull(other)
			return
	_assigned[index] = letter
	_pulled.append(index)
	_composition_updated()

func _return_tile(position_in_word: int) -> void:
	_assigned.erase(_pulled[position_in_word])
	_pulled.remove_at(position_in_word)
	# Return wildcards before matching natural letters.
	for index in _pulled.duplicate():
		if _assigned.has(index):
			for other in _order:
				if other not in _pulled and _session.rack[other] == _assigned[index]:
					_pulled[_pulled.find(index)] = other
					_assigned.erase(index)
					break
	_composition_updated()

func _composition_updated() -> void:
	composition_changed.emit()

func _shuffle() -> void:
	var slots: Array[int] = []
	for slot: int in range(_order.size()):
		if not _pulled.has(_order[slot]):
			slots.append(slot)
	for index: int in range(slots.size() - 1, 0, -1):
		var other := _shuffle_rng.randi_range(0, index)
		var previous := _order[slots[index]]
		_order[slots[index]] = _order[slots[other]]
		_order[slots[other]] = previous
	refresh()
