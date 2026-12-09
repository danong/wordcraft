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
const GRID_DOT := Color("#3a484d")
const TRACK := Color("#7d8d93")
const RACK_STEP := 36.0
const RACK_CENTER := ORIGIN.x + CELL * Session.WIDTH * 0.5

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
var board_words_title: Label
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
	_label("wordcraft", Vector2(36, 25), 30, INK)
	phase_label = _label("", Vector2(36, 77), 15, MUTED)
	wave_button = _button("Start wave", Vector2(945, 29), _start_wave)
	speed_button = _button("Speed ×1", Vector2(824, 29), _toggle_speed)
	detail = _label("", Vector2(770, 108), 16, INK)
	detail.size.x = 310
	detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	board_words_title = _label("board words", Vector2(770, 493), 15, MUTED)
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
	hint_button = _button("Find a word", Vector2(625, 714), _hint)
	exchange_button = _button("Exchange", Vector2(625, 754), _exchange)
	note = _label("", Vector2(770, 714), 14, MUTED)
	note.size.x = 310
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_button("Restart", Vector2(945, 754), _restart)
	_refresh()
	if not session.corpus_ready:
		note.text = "The playable corpus failed to load."
		push_error("Playable corpus is missing or invalid.")
	else:
		print("WORDCRAFT_READY")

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
	button.flat = true
	button.pressed.connect(callback)
	add_child(button)
	return button

func _start_wave() -> void:
	if not session.start_wave():
		return
	pulled_tiles.clear()
	print("WORDCRAFT_WAVE ", combat.wave)
	note.text = ""
	_refresh()

func _toggle_speed() -> void:
	fast = not fast
	speed_button.text = "Speed ×2" if fast else "Speed ×1"

func _restart() -> void:
	session = Session.new()
	print("WORDCRAFT_RESTARTED")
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
				print("WORDCRAFT_CLEARED ", combat.wave, " RACK ", session.rack.length())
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
	var options := session.hints()
	note.text = "Try " + ", ".join(options) + "." if not options.is_empty() else "Exchange letters or start the next wave."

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
	var definition: Dictionary = session.definition_for(word)
	if not selected.is_empty():
		definition = selected["definition"]
	detail.text = ""
	if not definition.is_empty():
		detail.text = "%s   /   %d pts\n\n%s  ·  %s" % [
			definition["word"], int(definition["score"]), definition["delivery"].capitalize(), ", ".join(definition["effects"])]
		if definition.get("standard", false):
			detail.text += "  ·  Standard"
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
	board_words_title.visible = not summaries.is_empty()
	word_list.text = "\n".join(summaries)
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
		var definition: Dictionary = session.definition_for(Session.normalize(candidate))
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
				var kind := "STANDARD" if selected["definition"].get("standard", false) else "CATALOG"
				print("WORDCRAFT_PLACED ", word, " ", kind)
				pulled_tiles.clear()
				note.text = "Tower placed."
		_refresh()

func center(cell: Vector2) -> Vector2:
	return ORIGIN + (cell + Vector2(0.5, 0.5)) * CELL

func _draw() -> void:
	draw_line(Vector2(36, 94), Vector2(1080, 94), LINE)
	_draw_rack()
	_draw_board()
	_draw_combat()

func _draw_rack() -> void:
	var rack := session.rack
	for index: int in rack.length():
		if not pulled_tiles.has(index):
			var offset := (index - (rack.length() - 1) * 0.5) * RACK_STEP
			_draw_glyph(Vector2(RACK_CENTER + offset, 729), rack[index], 22, INK)
	var draft := candidate
	for index: int in draft.length():
		var offset := (index - (draft.length() - 1) * 0.5) * RACK_STEP
		_draw_glyph(Vector2(RACK_CENTER + offset, 773), draft[index], 25, ACCENT)

func _draw_board() -> void:
	var highlight := session.can_build() and session.buildable(hovered)
	for y: int in range(Session.HEIGHT + 1):
		for x: int in range(Session.WIDTH + 1):
			var corner := Vector2i(x, y)
			var tint := GRID_DOT
			if highlight and Rect2i(hovered, Vector2i(2, 2)).has_point(corner):
				tint = ACCENT
			_draw_glyph(ORIGIN + Vector2(corner) * CELL, "·", 15, tint)
	for route: PackedVector2Array in session.routes:
		_draw_glyph(center(route[0]), ">", 21, MUTED)
		for index: int in range(1, route.size() - 1):
			_draw_glyph(center(route[index]), ":", 16, TRACK)
	var core_color := Color("#ff9577") if core_flash > 0.0 else ACCENT
	_draw_glyph(center(Vector2(13, 6)), "@", 26, core_color)
	if preview_range > 0.0:
		_draw_ring(center(Vector2(hovered)), CELL * preview_range, Color("#648776"))
	if not preview_letter.is_empty():
		_draw_glyph(center(Vector2(hovered)), preview_letter, 26, Color("#86ae94"))
	for tower: Dictionary in session.towers:
		var cell: Vector2i = tower["cell"]
		var spot := center(Vector2(cell))
		var word: String = tower["definition"]["word"]
		var tint := effect_color(tower["definition"]["effects"][0])
		var symbol := word.left(1)
		if tower == selected:
			symbol = "[" + symbol + "]"
		_draw_glyph(spot, symbol, 26, tint)
		if not tower.get("enchantments", []).is_empty():
			_draw_glyph(spot + Vector2(15, -14), "+", 12, tint)

func _draw_combat() -> void:
	for attack in combat.attacks:
		var tint := effect_color(attack.effect)
		tint.a = clampf(attack.ttl * 7.0, 0.0, 1.0)
		var start := center(attack.start)
		var finish := center(attack.end)
		if attack.radius > 0.0:
			_draw_ring(start, CELL * attack.radius, tint)
		elif attack.delivery == "beam":
			var steps := maxi(1, ceili(start.distance_to(finish) / 12.0))
			for index: int in range(steps + 1):
				var point := start.lerp(finish, float(index) / steps)
				if _board_contains(point):
					_draw_glyph(point, "+", 14, tint)
		else:
			var progress := clampf(1.0 - attack.ttl / 0.19, 0.0, 1.0)
			_draw_glyph(start.lerp(finish, progress), "*", 17, tint)
	for enemy in combat.enemies:
		var spot := center(enemy.position)
		var tint := Color("#e69c77")
		if enemy.poison > 0.0:
			tint = effect_color("poison")
		elif enemy.burn > 0.0:
			tint = effect_color("burn")
		elif enemy.slow > 0.0 or enemy.stun > 0.0:
			tint = effect_color("slow")
		var symbol := "#" if enemy.kind == "tank" else ("x" if enemy.kind == "runner" else "o")
		_draw_glyph(spot, symbol, 24, tint)
		var health := clampi(ceili(4.0 * enemy.hp / enemy.max_hp), 1, 4)
		_draw_glyph(spot + Vector2(0, -15), "─".repeat(health), 8, tint)

func _draw_glyph(spot: Vector2, symbol: String, font_size: int, tint: Color) -> void:
	var baseline := (FONT.get_ascent(font_size) - FONT.get_descent(font_size)) * 0.5
	draw_string(FONT, spot + Vector2(-CELL * 0.5, baseline), symbol, HORIZONTAL_ALIGNMENT_CENTER, CELL, font_size, tint)

func _draw_ring(spot: Vector2, radius: float, tint: Color) -> void:
	var count := maxi(8, roundi(TAU * radius / 17.0))
	for index: int in count:
		var point := spot + Vector2.from_angle(float(index) * TAU / count) * radius
		if _board_contains(point):
			_draw_glyph(point, "·", 14, tint)

func _board_contains(point: Vector2) -> bool:
	return Rect2(ORIGIN, Vector2(Session.WIDTH, Session.HEIGHT) * CELL).has_point(point)

func effect_color(effect: String) -> Color:
	match effect:
		"poison": return Color("#b8df79")
		"burn": return Color("#f2a25e")
		"slow", "stun": return Color("#92c5ed")
		_: return ACCENT
