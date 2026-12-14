extends Control

const Session := preload("res://src/session.gd")
const UI := preload("res://src/ui_theme.gd")
const RackView := preload("res://src/rack_view.gd")

var popup: ColorRect
var session: Session
var page: Control
var rack_view: RackView
var refresh: Callable
var strip := Label.new()

func setup(run: Session, body: Control, rack: RackView, sidebar: VBoxContainer, update: Callable) -> void:
	session = run
	page = body
	rack_view = rack
	refresh = update
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	sidebar.add_child(strip)
	strip.add_theme_font_size_override("font_size", 13)
	strip.add_theme_color_override("font_color", UI.WORD)
	strip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	strip.visible = not session.buff.is_empty()
	if strip.visible:
		_update_strip()
		UI.stat_tooltip(strip, strip.tooltip_text)

func _update_strip() -> void:
	var names := PackedStringArray()
	var details := PackedStringArray([session.buff + "   " + session.buff_description(session.buff)])
	for id in session.perks:
		names.append(id)
		details.append(id + "   " + Session.Passives.PERKS[id][0])
	strip.text = session.buff + ("   /   " + " · ".join(names) if not names.is_empty() else "")
	strip.tooltip_text = "\n".join(details)

func close() -> void:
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
	popup.color = Color(0.12, 0.15, 0.16, 0.48)
	add_child(popup)
	popup.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	popup.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return UI.menu_panel(center, title, 510)

func open() -> void:
	var panel := _panel("Shop   /   COINS %d" % session.coins)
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
	panel.add_child(UI.label("PERKS   /   %d coins" % cost if cost >= 0 else "PERKS   /   FULL", 14, UI.MUTED))
	for id: String in session.perk_offers():
		UI.choice(panel, id, Session.Passives.PERKS[id][0], _purchase_perk.bind(id), session.coins < cost)
	if not session.perks.is_empty():
		var owned := UI.label("Owned   " + " · ".join(session.perks), 14, UI.ACCENT)
		panel.add_child(owned)
		var details := PackedStringArray()
		for id in session.perks:
			details.append(id + "   " + Session.Passives.PERKS[id][0])
		UI.stat_tooltip(owned, "\n".join(details))
	_focus_panel(UI.button(panel, "Close", close))

func _purchase_perk(id: String) -> void:
	if session.buy_perk(id):
		_update_strip()
		open()

func _swap() -> void:
	var panel := _panel("Replace a tile")
	var grid := GridContainer.new()
	grid.columns = 8
	panel.add_child(grid)
	for index in session.rack.length():
		_tile(UI.button(grid, session.rack[index], letters.bind(index, true)), 55)
	_focus_panel(UI.button(panel, "Back", open))

func letters(index: int, swap: bool) -> void:
	var panel := _panel("Swap %s   /   COINS %d" % [session.rack[index], session.level.balance.swap] if swap else "Wildcard")
	var grid := GridContainer.new()
	grid.columns = 7
	panel.add_child(grid)
	for letter in "ABCDEFGHIJKLMNOPQRSTUVWXYZ":
		var button := UI.button(grid, letter, func() -> void:
			if swap:
				if session.swap_letter(index, letter):
					rack_view.clear_draft()
			else:
				rack_view.assign_wildcard(index, letter)
			close())
		_tile(button, 68)
		button.disabled = letter == session.rack[index]
	_focus_panel(UI.button(panel, "Back", _swap if swap else close))

func _tile(button: Button, width: int) -> void:
	button.custom_minimum_size.x = width
	button.add_theme_font_override("font", UI.DISPLAY)
	var face := UI.stock()
	face.shadow_size = 2
	face.shadow_offset.y = 2
	face.border_width_bottom = 3
	button.add_theme_stylebox_override("normal", face)

func _focus_panel(back: Button) -> void:
	# Keep Tab inside the modal, including when every purchase is disabled.
	for node in popup.find_children("*", "Button", true, false):
		var first := node as Button
		if not first.disabled:
			back.focus_next = back.get_path_to(first)
			first.focus_previous = first.get_path_to(back)
			break
	back.grab_focus()
