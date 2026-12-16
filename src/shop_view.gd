extends Control

const Session := preload("res://src/session.gd")
const UI := preload("res://src/ui_theme.gd")
const RackView := preload("res://src/rack_view.gd")

var popup: ColorRect
var session: Session
var page: Control
var rack_view: RackView
var refresh: Callable
var wildcard: Button
var swap_tile: Button
var perk: Button
var strip := HBoxContainer.new()
var _letters: Array[Button] = []

func setup(run: Session, body: Control, rack: RackView, sidebar: VBoxContainer, update: Callable) -> void:
	session = run
	page = body
	rack_view = rack
	refresh = update
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	sidebar.add_child(strip)
	strip.custom_minimum_size.y = 22
	strip.visible = not session.buff.is_empty()
	if strip.visible:
		_update_strip()
	if session.level.balance.elemental:
		var row := HBoxContainer.new()
		row.alignment = BoxContainer.ALIGNMENT_CENTER if UI.phone else BoxContainer.ALIGNMENT_END
		sidebar.add_child(row)
		wildcard = UI.button(row, "Wildcard −%d" % session.level.balance.wildcard, _buy_wildcard)
		swap_tile = UI.button(row, "Swap −%d" % session.level.balance.swap, _swap)
		perk = UI.button(row, "Buy perk", open)
		refresh_items()

func _buy_wildcard() -> void:
	if session.buy_wildcard():
		refresh.call()

func refresh_items() -> void:
	if wildcard == null:
		return
	var locked := not session.can_build()
	wildcard.disabled = (locked or session.coins < session.level.balance.wildcard
		or session.rack.length() >= session.rack_capacity)
	swap_tile.disabled = locked or session.coins < session.level.balance.swap or session.rack.is_empty()
	var cost := session.perk_cost()
	perk.text = "Buy perk −%d" % cost if cost >= 0 else "Perks full"
	perk.disabled = locked or session.buff.is_empty() or cost < 0 or session.coins < cost

func _update_strip() -> void:
	for child in strip.get_children():
		strip.remove_child(child)
		child.queue_free()
	for id: String in [session.buff] + session.perks:
		var effect: String = session.buff_description(id) if id == session.buff else Session.Passives.perk_entry(id, session.level.balance)[0]
		var miniature := Control.new()
		miniature.custom_minimum_size.x = 18
		if UI.phone:
			miniature.custom_minimum_size = Vector2(42, 42)
			miniature.gui_input.connect(UI.show_explanation.bind(miniature))
		miniature.tooltip_text = id + "   " + effect
		miniature.draw.connect(func() -> void: UI.emblem(miniature, id, miniature.size / 2, 8))
		strip.add_child(miniature)
		if session.perks.size() <= 2 or id == session.buff:
			var badge := UI.label(id, 15, UI.PLATES[id][1])
			strip.add_child(badge)
			UI.highlight(badge, UI.PLATES[id][1])
			UI.stat_tooltip(badge, effect)

func close() -> void:
	_letters.clear()
	if popup != null:
		remove_child(popup)
		popup.queue_free()
		popup = null
	page.process_mode = Node.PROCESS_MODE_INHERIT
	refresh.call()

func _panel(title: String) -> VBoxContainer:
	close()
	page.process_mode = Node.PROCESS_MODE_DISABLED
	popup = ColorRect.new()
	popup.color = Color(0.12, 0.15, 0.16, 0.32)
	add_child(popup)
	popup.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	popup.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return UI.menu_panel(center, title, 480 if UI.phone else 510)

func _coins(amount: int) -> String:
	if session.level.balance.elemental:
		return "%d Ink" % amount
	return "1 coin" if amount == 1 else "%d coins" % amount

func _legacy_shop() -> VBoxContainer:
	var panel := _panel("Shop   ·   " + _coins(session.coins))
	var rules := session.level.balance
	var row := HBoxContainer.new()
	panel.add_child(row)
	var wild := UI.button(row, "Wildcard  %d" % rules.wildcard, func() -> void:
		if session.buy_wildcard():
			close())
	wild.disabled = session.coins < rules.wildcard or session.rack.length() >= session.rack_capacity
	wild.tooltip_text = "Add ? to an empty rack slot. Type or choose any letter."
	var swap := UI.button(row, "Swap  %d" % rules.swap, _swap)
	swap.disabled = session.coins < rules.swap or session.rack.is_empty()
	swap.tooltip_text = "Replace one tile and clear the draft."
	panel.add_child(HSeparator.new())
	if not session.buff.is_empty():
		panel.add_child(UI.label("%s  ·  %s" % [session.buff, session.buff_description(session.buff)], 15, UI.WORD))
	var cost := session.perk_cost()
	panel.add_child(UI.label("Perks   ·   " + _coins(cost) if cost >= 0 else "Perks full", 16, UI.MUTED))
	return panel

func open() -> void:
	var title := "Buy perk   ·   " + _coins(session.perk_cost())
	var panel := _panel(title) if session.level.balance.elemental else _legacy_shop()
	var cost := session.perk_cost()
	var choices := session.perk_offers()
	var offers := GridContainer.new()
	offers.columns = clampi(choices.size(), 1, 2 if UI.phone else 4)
	offers.add_theme_constant_override("v_separation", 12)
	offers.add_theme_constant_override("separation", 12)
	panel.add_child(offers)
	for id: String in choices:
		UI.printed_card(offers, id, Session.Passives.perk_entry(id, session.level.balance)[0],
			_purchase_perk.bind(id), session.coins < cost)
	if not session.perks.is_empty():
		var owned := UI.label("Owned   " + " · ".join(session.perks), 14, UI.ACCENT)
		panel.add_child(owned)
		var details := PackedStringArray()
		for id in session.perks:
			details.append(id + "   " + Session.Passives.perk_entry(id, session.level.balance)[0])
		UI.stat_tooltip(owned, "\n".join(details))
	_focus_panel(UI.button(panel, "Close", close))

func _purchase_perk(id: String) -> void:
	if session.buy_perk(id):
		_update_strip()
		if session.level.balance.elemental:
			close()
		else:
			open()

func select_key(event: InputEventKey) -> void:
	if _letters.is_empty() or not event.pressed or event.ctrl_pressed or event.meta_pressed or event.alt_pressed:
		return
	var letter := String.chr(event.unicode).to_upper() if event.unicode else ""
	if event.keycode >= KEY_A and event.keycode <= KEY_Z:
		letter = String.chr(event.keycode)
	for tile in _letters:
		if not tile.disabled and tile.text == letter:
			tile.grab_focus()
			get_viewport().set_input_as_handled()
			return

func _tray(panel: VBoxContainer, columns: int) -> GridContainer:
	var grid := GridContainer.new()
	grid.columns = columns
	grid.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	var stock := UI.stock()
	stock.bg_color = Color("#e7dbc1")
	stock.border_width_bottom = 4
	grid.draw.connect(func() -> void: grid.draw_style_box(stock, Rect2(Vector2.ZERO, grid.size).grow(12)))
	panel.add_theme_constant_override("separation", 20)
	panel.add_child(grid)
	return grid

func _finish_tray(panel: VBoxContainer, back: Callable) -> void:
	var footer := HBoxContainer.new()
	panel.add_child(footer)
	var keys := UI.label("Type or move   ·   Enter to choose", 13, UI.MUTED)
	keys.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	footer.add_child(keys)
	_focus_panel(UI.button(footer, "Back", back))
	for tile in _letters:
		if not tile.disabled:
			tile.grab_focus()
			break

func _swap() -> void:
	var panel := _panel("Choose a tile")
	var grid := _tray(panel, 8)
	for index in rack_view.tile_order():
		_tile(UI.button(grid, session.rack[index], letters.bind(index, true)))
	_finish_tray(panel, close if session.level.balance.elemental else open)

func letters(index: int, swap: bool) -> void:
	var panel := _panel("Swap   ·   " + _coins(session.level.balance.swap) if swap else "Wildcard")
	if swap:
		var outgoing := UI.label(session.rack[index], 26, UI.WORD)
		outgoing.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		outgoing.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		outgoing.custom_minimum_size = Vector2(52, 50)
		outgoing.add_theme_stylebox_override("normal", UI.stock())
		panel.add_child(outgoing)
		if not UI.still:
			outgoing.pivot_offset = Vector2(26, 25)
			outgoing.create_tween().tween_property(outgoing, "scale", Vector2.ONE, 0.18).from(Vector2.ONE * 1.35)
	var grid := _tray(panel, 8)
	for letter in "ABCDEFGHIJKLMNOPQRSTUVWXYZ":
		var button := UI.button(grid, letter, func() -> void:
			if swap:
				if session.swap_letter(index, letter):
					rack_view.accept_swap()
			else:
				rack_view.assign_wildcard(index, letter)
			close()
			if swap:
				rack_view.impress(index))
		_tile(button)
		button.disabled = letter == session.rack[index]
	_finish_tray(panel, _swap if swap else close)

func _tile(button: Button) -> void:
	_letters.append(button)
	button.pivot_offset = Vector2(25, 25)
	button.custom_minimum_size = Vector2(50, 50)
	button.add_theme_font_override("font", UI.DISPLAY)
	button.add_theme_font_size_override("font_size", 23)
	for state in ["normal", "hover", "pressed", "focus"]:
		var face := UI.stock()
		face.set_corner_radius_all(5)
		face.shadow_size = 3
		face.shadow_offset.y = 3
		face.border_width_bottom = 4
		if state != "normal":
			face.bg_color = UI.WASH
			face.border_color = UI.ACCENT
		button.add_theme_stylebox_override(state, face)
	button.focus_entered.connect(func() -> void:
		if not UI.still:
			button.create_tween().tween_property(button, "scale", Vector2.ONE * 1.08, 0.1))
	button.focus_exited.connect(func() -> void:
		button.create_tween().tween_property(button, "scale", Vector2.ONE, 0 if UI.still else 0.1))

func _focus_panel(back: Button) -> void:
	# Keep Tab inside the modal, including when every purchase is disabled.
	for node in popup.find_children("*", "Button", true, false):
		var first := node as Button
		if not first.disabled:
			back.focus_next = back.get_path_to(first)
			first.focus_previous = first.get_path_to(back)
			break
	back.grab_focus()
