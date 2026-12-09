extends Control

const Session := preload("res://src/session.gd")
const ORIGIN := Vector2(36, 108)
const CELL := 50.0
const INK := Color("#e1e8e2")
const MUTED := Color("#a1b1b4")
const ACCENT := Color("#a9e6b2")
const LINE := Color("#29383f")
const PATH := Color("#1e3036")

var session := Session.new()
var font := SystemFont.new()
var entry := LineEdit.new()
var rack_label := Label.new()
var note := Label.new()
var detail := Label.new()
var selected: Dictionary = {}
var hovered := Vector2i(-1, -1)

func _ready() -> void:
	print("LEXICON_TD_READY")
	font.font_names = PackedStringArray(["DejaVu Sans Mono", "monospace"])
	var terminal := Theme.new()
	terminal.default_font = font
	terminal.default_font_size = 17
	theme = terminal
	_label("LEXICON TD", Vector2(36, 25), 30, ACCENT)
	_label("BUILD GRID   /   TWO LANES", Vector2(36, 77), 15, MUTED)
	detail = _label("", Vector2(770, 108), 16, INK)
	detail.size.x = 310
	detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	rack_label = _label("", Vector2(36, 725), 20, ACCENT)
	_label("WORD", Vector2(36, 764), 16, MUTED)
	entry.position = Vector2(103, 754)
	entry.size = Vector2(255, 40)
	entry.placeholder_text = "Type a word"
	entry.max_length = 10
	add_child(entry)
	entry.text_changed.connect(_update_word)
	_button("Exchange", Vector2(370, 754), _exchange)
	note = _label("", Vector2(480, 765), 15, MUTED)
	_refresh()
	entry.grab_focus()

func _label(value: String, pos: Vector2, size_px: int, color: Color) -> Label:
	var label := Label.new()
	label.position = pos
	label.text = value
	label.add_theme_font_size_override("font_size", size_px)
	label.add_theme_color_override("font_color", color)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(label)
	return label

func _button(value: String, pos: Vector2, callback: Callable) -> Button:
	var button := Button.new()
	button.text = value
	button.position = pos
	button.custom_minimum_size = Vector2(100, 40)
	button.pressed.connect(callback)
	add_child(button)
	return button

func _exchange() -> void:
	note.text = "Rack exchanged." if session.exchange() else "Exchange already used."
	_refresh()
	entry.grab_focus()

func _update_word(_value: String) -> void:
	selected = {}
	note.text = "" if entry.text.is_empty() else session.word_error(entry.text)
	_refresh()

func _refresh() -> void:
	rack_label.text = "RACK   " + "  ".join(session.rack.split(""))
	var word := Session.normalize(entry.text)
	var definition: Dictionary = session.catalog.get(word, {})
	if not selected.is_empty():
		definition = selected["definition"]
	detail.text = "TOWER\n\nType a word to preview.\nClick an open cell to place.\nClick a tower to inspect."
	if not definition.is_empty():
		detail.text = "TOWER\n\n%s   /   %s POINTS\n\n%s  ·  %s" % [
			definition["word"], definition["score"], definition["delivery"].capitalize(), ", ".join(definition["effects"])]
		var definitions: Array = definition["definitions"]
		if not definitions.is_empty():
			detail.text += "\n\n" + str(definitions[0])
	queue_redraw()

func _input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		hovered = Vector2i(((event.position - ORIGIN) / CELL).floor())
		queue_redraw()
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var cell := Vector2i(((event.position - ORIGIN) / CELL).floor())
		if not Rect2i(0, 0, Session.WIDTH, Session.HEIGHT).has_point(cell):
			return
		if session.occupancy.has(cell):
			selected = session.occupancy[cell]
			note.text = "Inspecting tower."
		elif not entry.text.is_empty():
			note.text = session.place(entry.text, cell)
			if note.text.is_empty():
				selected = session.occupancy[cell]
				entry.clear()
				note.text = "Tower placed."
		_refresh()
		entry.grab_focus()

func center(cell: Vector2) -> Vector2:
	return ORIGIN + (cell + Vector2(0.5, 0.5)) * CELL

func _draw() -> void:
	for y: int in Session.HEIGHT:
		for x: int in Session.WIDTH:
			var cell := Vector2i(x, y)
			var rect := Rect2(ORIGIN + Vector2(cell) * CELL, Vector2.ONE * CELL)
			var fill := Color("#11191e")
			if session.road.has(cell):
				fill = PATH
			elif hovered == cell:
				fill = Color("#233832")
			draw_rect(rect, fill)
			draw_rect(rect, LINE, false)
	for route: PackedVector2Array in session.routes:
		for point: Vector2 in route:
			draw_circle(center(point), 2, MUTED)
	draw_circle(center(Vector2(13, 6)), 13, ACCENT, false, 2)
	for tower: Dictionary in session.towers:
		var cell: Vector2i = tower["cell"]
		var spot := center(Vector2(cell))
		var word: String = tower["definition"]["word"]
		draw_rect(Rect2(spot - Vector2(21, 21), Vector2(42, 42)), ACCENT, false)
		draw_string(font, spot + Vector2(-9, 9), word.left(1), HORIZONTAL_ALIGNMENT_LEFT, -1, 29, ACCENT)
