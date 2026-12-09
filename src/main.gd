extends Control

const CombatRuntime := preload("res://src/combat.gd")
const Session := preload("res://src/session.gd")
const ORIGIN := Vector2(36, 108)
const CELL := 50.0
const INK := Color("#e1e8e2")
const MUTED := Color("#a1b1b4")
const ACCENT := Color("#a9e6b2")
const LINE := Color("#29383f")
const PATH := Color("#1e3036")

var session := Session.new()
var combat: CombatRuntime:
	get:
		return session.combat
var phase_label: Label
var wave_button: Button
var fast := false
var font := SystemFont.new()
var entry := LineEdit.new()
var rack_label: Label
var note: Label
var detail: Label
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
	phase_label = _label("", Vector2(36, 77), 15, MUTED)
	wave_button = _button("Start wave", Vector2(945, 29), _start_wave)
	_button("Speed ×2", Vector2(824, 29), _toggle_speed)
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
	_button("Restart", Vector2(945, 754), _restart)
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

func _start_wave() -> void:
	combat.start_wave()
	print("LEXICON_TD_WAVE ", combat.wave)
	note.text = ""
	_refresh()

func _toggle_speed() -> void:
	fast = not fast
	note.text = "Speed ×2" if fast else "Speed ×1"

func _restart() -> void:
	session = Session.new()
	print("LEXICON_TD_RESTARTED")
	selected = {}
	entry.clear()
	note.text = "New session."
	_refresh()
	entry.grab_focus()

func _physics_process(_delta: float) -> void:
	if not combat.active:
		return
	for tick: int in (2 if fast else 1):
		if session.step():
			if combat.outcome.is_empty():
				note.text = "Wave cleared. Rack replenished."
			elif combat.outcome == "won":
				note.text = "Victory. Core held for all ten waves."
			else:
				note.text = "Defeat. The core fell."
			break
	_refresh()

func _exchange() -> void:
	if combat.active or not combat.outcome.is_empty():
		return
	note.text = "Rack exchanged." if session.exchange() else "Exchange already used."
	_refresh()
	entry.grab_focus()

func _update_word(_value: String) -> void:
	selected = {}
	note.text = "" if entry.text.is_empty() else session.word_error(entry.text)
	_refresh()

func _refresh() -> void:
	var phase := "DEFEND" if combat.active else "BUILD"
	if not combat.outcome.is_empty():
		phase = "VICTORY" if combat.outcome == "won" else "DEFEAT"
	phase_label.text = "%s   /   WAVE %02d/10   /   CORE %02d/20" % [phase, combat.wave, combat.core]
	wave_button.disabled = combat.active or not combat.outcome.is_empty()
	entry.editable = not combat.active and combat.outcome.is_empty()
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
		elif not entry.text.is_empty() and not combat.active and combat.outcome.is_empty():
			note.text = session.place(entry.text, cell)
			if note.text.is_empty():
				selected = session.occupancy[cell]
				print("LEXICON_TD_PLACED ", Session.normalize(entry.text))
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

	for attack in combat.attacks:
		var tint := effect_color(attack.effect)
		tint.a = clampf(attack.ttl * 6.0, 0.0, 1.0)
		if attack.radius > 0.0:
			draw_arc(center(attack.start), CELL * attack.radius, 0.0, TAU, 48, tint, 2.0, true)
		else:
			draw_line(center(attack.start), center(attack.end), tint, 2.0, true)
	for enemy in combat.enemies:
		var spot := center(enemy.position)
		var tint := Color("#e69c77")
		if enemy.poison > 0.0:
			tint = effect_color("poison")
		elif enemy.burn > 0.0:
			tint = effect_color("burn")
		elif enemy.slow > 0.0 or enemy.stun > 0.0:
			tint = effect_color("slow")
		var radius := 10.0 if enemy.kind == "tank" else (5.0 if enemy.kind == "runner" else 7.0)
		draw_circle(spot, radius, tint)
		draw_rect(Rect2(spot + Vector2(-10, -15), Vector2(20, 3)), PATH)
		draw_rect(Rect2(spot + Vector2(-10, -15), Vector2(20 * enemy.hp / enemy.max_hp, 3)), tint)

func effect_color(effect: String) -> Color:
	match effect:
		"poison": return Color("#b8df79")
		"burn": return Color("#f2a25e")
		"slow", "stun": return Color("#92c5ed")
		_: return ACCENT
