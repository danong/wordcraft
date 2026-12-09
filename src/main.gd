extends Control

const BoardWords := preload("res://src/board_words.gd")
const CombatRuntime := preload("res://src/combat.gd")
const Session := preload("res://src/session.gd")
const FONT := preload("res://assets/DejaVuSansMono.ttf")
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
var speed_button: Button
var exchange_button: Button
var hint_button: Button
var core_flash := 0.0
var pulled_tiles: Array[int] = []
var candidate: String:
	get:
		var word := ""
		for index: int in pulled_tiles:
			word += session.rack[index]
		return word
var note: Label
var detail: Label
var word_list: Label
var preview: Label
var preview_range := 0.0
var preview_letter := ""
var selected: Dictionary = {}
var hovered := Vector2i(-1, -1)

func _ready() -> void:
	var terminal := Theme.new()
	terminal.default_font = FONT
	terminal.default_font_size = 17
	theme = terminal
	_label("LEXICON TD", Vector2(36, 25), 30, ACCENT)
	phase_label = _label("", Vector2(36, 77), 15, MUTED)
	wave_button = _button("Start wave", Vector2(945, 29), _start_wave)
	speed_button = _button("Speed ×1", Vector2(824, 29), _toggle_speed)
	detail = _label("", Vector2(770, 108), 16, INK)
	detail.size.x = 310
	detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_label("BOARD WORDS", Vector2(770, 493), 17, ACCENT)
	var scroll := ScrollContainer.new()
	scroll.position = Vector2(770, 525)
	scroll.size = Vector2(310, 112)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	word_list = Label.new()
	word_list.add_theme_font_size_override("font_size", 15)
	scroll.add_child(word_list)
	preview = _label("", Vector2(770, 654), 15, ACCENT)
	preview.size.x = 310
	preview.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_label("RACK", Vector2(36, 725), 16, MUTED)
	hint_button = _button("Find a word", Vector2(625, 714), _hint)
	_label("WORD", Vector2(36, 764), 16, MUTED)
	exchange_button = _button("Exchange", Vector2(625, 754), _exchange)
	note = _label("", Vector2(770, 714), 14, MUTED)
	note.size.x = 310
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_button("Restart", Vector2(945, 754), _restart)
	_refresh()
	if session.catalog.is_empty():
		note.text = "The playable catalog failed to load."
		push_error("Playable catalog is missing or invalid.")
	else:
		print("LEXICON_TD_READY")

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
	button.custom_minimum_size = Vector2(108, 36)
	button.focus_mode = Control.FOCUS_NONE
	button.pressed.connect(callback)
	add_child(button)
	return button

func _start_wave() -> void:
	if not session.start_wave():
		return
	pulled_tiles.clear()
	print("LEXICON_TD_WAVE ", combat.wave)
	note.text = ""
	_refresh()

func _toggle_speed() -> void:
	fast = not fast
	speed_button.text = "Speed ×2" if fast else "Speed ×1"

func _restart() -> void:
	session = Session.new()
	print("LEXICON_TD_RESTARTED")
	selected = {}
	core_flash = 0.0
	pulled_tiles.clear()
	note.text = "New session."
	_refresh()

func _physics_process(delta: float) -> void:
	if core_flash > 0.0:
		core_flash = maxf(0.0, core_flash - delta)
		_update_phase()
		queue_redraw()
	if not combat.active:
		return
	var previous_core := combat.core
	for tick: int in (2 if fast else 1):
		if session.step():
			if combat.outcome.is_empty():
				note.text = "Wave cleared. Rack replenished."
				print("LEXICON_TD_CLEARED ", combat.wave, " RACK ", session.rack.length())
			elif combat.outcome == "won":
				note.text = "Victory. Core held for all ten waves."
			else:
				note.text = "Defeat. The core fell."
			_refresh()
			break
	if combat.core < previous_core:
		core_flash = 0.42
	_update_phase()
	queue_redraw()

func _hint() -> void:
	var options: PackedStringArray = []
	for word: String in session.catalog:
		if Session.remainder(session.rack, word) != "!":
			options.append(word)
	note.text = "Try " + ", ".join(options.slice(0, 4)) + "." if not options.is_empty() else "Exchange letters or start the next wave."

func _exchange() -> void:
	if combat.active or not combat.outcome.is_empty():
		return
	if session.exchange():
		pulled_tiles.clear()
		note.text = "Rack exchanged."
	else:
		note.text = "Exchange already used."
	_refresh()

func _compose(event: InputEventKey) -> void:
	if not session.can_build() or not event.pressed or event.echo:
		return
	if event.ctrl_pressed or event.alt_pressed or event.meta_pressed:
		return
	match event.keycode:
		KEY_BACKSPACE:
			if not pulled_tiles.is_empty():
				pulled_tiles.pop_back()
		KEY_ESCAPE:
			pulled_tiles.clear()
		_:
			var code := event.unicode
			if not ((code >= 65 and code <= 90) or (code >= 97 and code <= 122)):
				return
			var letter := String.chr(code).to_upper()
			var pulled := false
			for index: int in range(session.rack.length()):
				if session.rack[index] == letter and not pulled_tiles.has(index):
					pulled_tiles.append(index)
					pulled = true
					break
			if not pulled:
				note.text = "No %s tile available." % letter
				return
	get_viewport().set_input_as_handled()
	selected = {}
	note.text = "" if candidate.length() < 3 else session.word_error(candidate)
	_refresh()

func _update_phase() -> void:
	var phase := "DEFEND" if combat.active else "BUILD"
	if not combat.outcome.is_empty():
		phase = "VICTORY" if combat.outcome == "won" else "DEFEAT"
	phase_label.text = "%s   /   WAVE %02d/10   /   CORE %02d/20" % [phase, combat.wave, combat.core]
	phase_label.modulate = Color("#f4a788") if core_flash > 0.0 else Color.WHITE

func _refresh() -> void:
	_update_phase()
	wave_button.disabled = not session.can_build()
	hint_button.disabled = not session.can_build()
	exchange_button.disabled = not session.can_build() or session.exchanges == 0
	var word := Session.normalize(candidate)
	var definition: Dictionary = session.catalog.get(word, {})
	if not selected.is_empty():
		definition = selected["definition"]
	detail.text = "TOWER\n\nType to pull rack tiles.\nClick an open cell to place.\nClick a tower to inspect."
	if not definition.is_empty():
		detail.text = "TOWER\n\n%s   /   %s POINTS\n\n%s  ·  %s" % [
			definition["word"], definition["score"], definition["delivery"].capitalize(), ", ".join(definition["effects"])]
		var modifier: String = definition["modifier"]
		if not modifier.is_empty():
			detail.text += "  ·  " + modifier.capitalize()
		var bonuses: Dictionary = selected.get("bonuses", {})
		var stats := CombatRuntime.stats(definition, bonuses)
		detail.text += "\n\nRange %.1f   Interval %.2fs" % [stats["range"], stats["interval"]]
		var effects: Array = definition["effects"]
		if effects.has("physical"):
			detail.text += "\nImpact %.1f" % stats["damage"]
		elif not effects.has("poison") and not effects.has("burn"):
			detail.text += "\nImpact %.1f" % (float(stats["damage"]) * 0.58)
		if float(stats["radius"]) > 0.0:
			detail.text += "   Area %.1f" % stats["radius"]
		if float(stats["critical"]) > 0.0:
			detail.text += "\nCritical %.0f%%" % (float(stats["critical"]) * 100)
		if effects.has("poison"):
			detail.text += "\nPoison %.1f/s for %.1fs" % [stats["intensity"], stats["duration"]]
		if effects.has("burn"):
			detail.text += "\nBurn %.1f/s for %.1fs" % [float(stats["intensity"]) * 1.7, stats["duration"]]
		if effects.has("slow"):
			detail.text += "\nSlow for %.1fs" % (float(stats["duration"]) * 0.85)
		if effects.has("stun"):
			detail.text += "\nStun for %.2fs" % minf(float(stats["duration"]) * 0.27, 0.75)
		if effects.has("knockback"):
			detail.text += "\nPush %.1f cells" % minf(1.15, 0.20 + 0.13 * float(stats["damage"]))
		for item: Dictionary in selected.get("enchantments", []):
			detail.text += "\n" + BoardWords.describe(item)
		var definitions: Array = definition["definitions"]
		if not definitions.is_empty():
			var explanation := str(definitions[int(definition.get("selected_sense", 0))])
			if explanation.length() > 150:
				explanation = explanation.left(147) + "…"
			detail.text += "\n\n" + explanation
	var summaries: PackedStringArray = []
	for item: Dictionary in session.board_words:
		summaries.append(BoardWords.describe(item))
	word_list.text = "Align three tower initials." if summaries.is_empty() else "\n".join(summaries)
	_update_hover()
	queue_redraw()

func _update_hover() -> void:
	preview.text = ""
	preview_range = 0.0
	preview_letter = ""
	if not selected.is_empty() and selected["cell"] == hovered:
		var stats := CombatRuntime.stats(selected["definition"], selected["bonuses"])
		preview_range = stats["range"]
	elif session.can_build() and session.buildable(hovered) and session.word_error(candidate).is_empty():
		var definition: Dictionary = session.catalog[Session.normalize(candidate)]
		preview_letter = str(definition["word"]).left(1)
		preview_range = CombatRuntime.stats(definition, {})["range"]
		var words := session.preview_words(candidate, hovered)
		var suggestions: PackedStringArray = []
		for item: Dictionary in words:
			suggestions.append(BoardWords.describe(item))
		if not suggestions.is_empty():
			preview.text = "FORMS\n" + "\n".join(suggestions)
	queue_redraw()

func _input(event: InputEvent) -> void:
	if event is InputEventKey:
		_compose(event)
		return
	if event is InputEventMouseMotion:
		var next_cell := Vector2i(((event.position - ORIGIN) / CELL).floor())
		if next_cell != hovered:
			hovered = next_cell
			_update_hover()
			queue_redraw()
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var cell := Vector2i(((event.position - ORIGIN) / CELL).floor())
		if not Rect2i(0, 0, Session.WIDTH, Session.HEIGHT).has_point(cell):
			return
		if session.occupancy.has(cell):
			selected = session.occupancy[cell]
			note.text = "Inspecting tower."
		elif not candidate.is_empty() and not combat.active and combat.outcome.is_empty():
			var word := candidate
			note.text = session.place(word, cell)
			if note.text.is_empty():
				selected = session.occupancy[cell]
				print("LEXICON_TD_PLACED ", word)
				pulled_tiles.clear()
				note.text = "Tower placed."
		_refresh()

func center(cell: Vector2) -> Vector2:
	return ORIGIN + (cell + Vector2(0.5, 0.5)) * CELL

func _draw() -> void:
	draw_line(Vector2(36, 94), Vector2(1080, 94), LINE)
	draw_line(Vector2(753, 108), Vector2(753, 708), LINE)
	var draft := candidate
	for index: int in range(10):
		var rack_tile := Rect2(103 + index * 42, 716, 36, 32)
		var word_tile := Rect2(103 + index * 42, 756, 36, 32)
		var available := index < session.rack.length() and not pulled_tiles.has(index)
		_draw_tile(rack_tile, session.rack[index] if available else "", INK)
		_draw_tile(word_tile, draft[index] if index < draft.length() else "", ACCENT)
	if draft.is_empty() and session.can_build():
		draw_string(FONT, Vector2(112, 778), "Type to pull tiles · Backspace to undo", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, MUTED)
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
		var track := PackedVector2Array()
		for point: Vector2 in route:
			track.append(center(point))
		draw_polyline(track, Color("#41555b"), 1.0, true)
		draw_string(FONT, track[0] + Vector2(-8, 6), "›", HORIZONTAL_ALIGNMENT_LEFT, -1, 22, ACCENT)
		for point: Vector2 in route:
			draw_circle(center(point), 2, MUTED)
	var core_center := center(Vector2(13, 6))
	var core_color := Color("#ff9577") if core_flash > 0.0 else ACCENT
	draw_rect(Rect2(core_center - Vector2(13, 13), Vector2(26, 26)), Color("#162528"))
	draw_rect(Rect2(core_center - Vector2(13, 13), Vector2(26, 26)), core_color, false, 2)
	draw_circle(core_center, 4, core_color)
	if preview_range > 0.0:
		_draw_board_ring(center(Vector2(hovered)), CELL * preview_range, Color(0.66, 0.90, 0.70, 0.67), 1.0)
	if not preview_letter.is_empty():
		draw_string(FONT, center(Vector2(hovered)) + Vector2(-9, 9), preview_letter, HORIZONTAL_ALIGNMENT_LEFT, -1, 29, Color("#86ae94"))
	for tower: Dictionary in session.towers:
		var cell: Vector2i = tower["cell"]
		var spot := center(Vector2(cell))
		var word: String = tower["definition"]["word"]
		var tint := effect_color(tower["definition"]["effects"][0])
		var tile := Rect2(spot - Vector2(21, 21), Vector2(42, 42))
		draw_rect(tile, Color("#233239"))
		draw_rect(tile, tint, false, 2.0 if tower == selected else 1.0)
		draw_string(FONT, spot + Vector2(-9, 9), word.left(1), HORIZONTAL_ALIGNMENT_LEFT, -1, 29, tint)
		if not tower.get("enchantments", []).is_empty():
			draw_circle(spot + Vector2(14, -14), 2.5, tint)

	for attack in combat.attacks:
		var tint := effect_color(attack.effect)
		tint.a = clampf(attack.ttl * 6.0, 0.0, 1.0)
		if attack.radius > 0.0:
			_draw_board_ring(center(attack.start), CELL * attack.radius, tint, 2.0)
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

func _draw_tile(rect: Rect2, letter: String, tint: Color) -> void:
	draw_rect(rect, Color("#151f24") if not letter.is_empty() else Color("#10171b"))
	draw_rect(rect, LINE, false)
	if not letter.is_empty():
		draw_string(FONT, rect.position + Vector2(12, 23), letter, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, tint)

func _draw_board_ring(spot: Vector2, radius: float, tint: Color, width: float) -> void:
	var bounds := Rect2(ORIGIN, Vector2(Session.WIDTH, Session.HEIGHT) * CELL)
	for segment: int in range(72):
		var start := spot + Vector2.from_angle(float(segment) * TAU / 72.0) * radius
		var finish := spot + Vector2.from_angle(float(segment + 1) * TAU / 72.0) * radius
		if bounds.has_point(start) and bounds.has_point(finish):
			draw_line(start, finish, tint, width, true)

func effect_color(effect: String) -> Color:
	match effect:
		"poison": return Color("#b8df79")
		"burn": return Color("#f2a25e")
		"slow", "stun": return Color("#92c5ed")
		_: return ACCENT
