extends Control

const Session := preload("res://src/session.gd")
const CombatRuntime := preload("res://src/combat.gd")
const Palette := preload("res://src/ui_theme.gd")
const FONT := Palette.FONT
const CELL := 50.0
const BOARD_SIZE := Vector2(Session.WIDTH, Session.HEIGHT) * CELL
const WORD_OFFSET := 14.0

var _session: Session
var _hovered := Vector2i(-1, -1)
var _selected: TowerInstance
var _preview_letter := ""
var _preview_upgrade := false
var _preview_range := 0.0
var _preview_words: Array[Dictionary] = []
var _core_flash := 0.0

func _init() -> void:
	custom_minimum_size = BOARD_SIZE
	mouse_filter = MOUSE_FILTER_IGNORE

func update_view(session: Session, hovered: Vector2i, selected: TowerInstance,
		preview_letter: String, preview_range: float, preview_words: Array[Dictionary],
		preview_upgrade: bool, core_flash: float) -> void:
	_session = session
	_hovered = hovered
	_selected = selected
	_preview_letter = preview_letter
	_preview_upgrade = preview_upgrade
	_preview_range = preview_range
	_preview_words = preview_words
	_core_flash = core_flash
	queue_redraw()

func cell_at(point: Vector2) -> Vector2i:
	return Vector2i((point / CELL).floor())

func _center(cell: Vector2) -> Vector2:
	return (cell + Vector2(0.5, 0.5)) * CELL

func _draw() -> void:
	if _session == null:
		return
	_draw_grid()
	_draw_tracks()
	if _preview_range > 0.0:
		_draw_ring(_center(Vector2(_hovered)), CELL * _preview_range, Palette.TRACK)
	_draw_words(_session.board_words, false)
	_draw_words(_preview_words, true)
	if not _preview_letter.is_empty():
		_glyph(_center(Vector2(_hovered)), _preview_letter, 27, Palette.ACCENT)
	for tower: TowerInstance in _session.towers:
		_draw_tower(tower)
	_draw_combat(_session.combat)

func _draw_grid() -> void:
	draw_rect(Rect2(Vector2.ZERO, BOARD_SIZE), Palette.LINE, false)
	for y: int in range(1, Session.HEIGHT):
		for x: int in range(1, Session.WIDTH):
			draw_rect(Rect2(Vector2(x, y) * CELL - Vector2.ONE, Vector2(2, 2)), Palette.GRID)
	if _session.can_build() and _session.buildable(_hovered):
		var cell := Rect2(Vector2(_hovered) * CELL + Vector2(2, 2), Vector2.ONE * (CELL - 4))
		draw_rect(cell, Palette.LINE)
		draw_rect(cell, Palette.TRACK, false)

func _draw_tracks() -> void:
	var visited_edges: Dictionary = {}
	var incoming: Dictionary = {}
	var route_index := 0
	for route: PackedVector2Array in _session.routes:
		for index: int in range(1, route.size()):
			var before := route[index - 1]
			var after := route[index]
			var edge := Vector4(before.x, before.y, after.x, after.y)
			if visited_edges.has(edge):
				continue
			visited_edges[edge] = true
			incoming[after] = int(incoming.get(after, 0)) + 1
			var start := _center(before)
			var end := _center(after)
			draw_line(start, end, Palette.TRACK, 2.0, true)
			if index % 3 == 2:
				_arrow(start.lerp(end, 0.60), (end - start).normalized(), Palette.TRACK)
		var entry := _center(route[0])
		route_index += 1
		draw_rect(Rect2(entry - Vector2(8, 8), Vector2(16, 16)), Palette.BG)
		_arrow(entry, (route[1] - route[0]).normalized(), Palette.ACCENT)
		_glyph(entry + Vector2(4, -17), "IN %02d" % route_index, 11, Palette.MUTED)
	for cell: Vector2 in incoming:
		if int(incoming[cell]) > 1:
			draw_circle(_center(cell), 5.0, Palette.TRACK, true, -1.0, true)
			draw_circle(_center(cell), 2.0, Palette.BG, true, -1.0, true)
	var first_route: PackedVector2Array = _session.routes[0]
	var core := _center(first_route[-1])
	var tint := Palette.DANGER if _core_flash > 0.0 else Palette.ACCENT
	var outline := Rect2(core - Vector2(16, 16), Vector2(32, 32))
	draw_rect(outline, Palette.BG)
	draw_rect(outline, tint, false)
	_glyph(core, "@", 23, tint)
	_glyph(core + Vector2(0, 24), "CORE", 11, tint)

func _arrow(spot: Vector2, direction: Vector2, tint: Color) -> void:
	var side := direction.orthogonal() * 4.0
	var back := spot - direction * 5.0
	draw_polyline(PackedVector2Array([back + side, spot + direction * 2.0, back - side]), tint, 1.5, true)

func _draw_words(words: Array[Dictionary], prospective: bool) -> void:
	var tint := Palette.WORD
	if prospective:
		tint.a *= 0.65
	for word: Dictionary in words:
		var cells: Array[Vector2i] = word["members"]
		var axis := Vector2(word["axis"])
		var offset := Vector2(0, WORD_OFFSET) if axis == Vector2.RIGHT else Vector2(WORD_OFFSET, 0)
		var start := _center(Vector2(cells.front())) + offset - axis * 18.0
		var finish := _center(Vector2(cells.back())) + offset + axis * 18.0
		if prospective:
			draw_dashed_line(start, finish, tint, 1.5, 4.0, true, true)
		else:
			draw_line(start, finish, tint, 1.5, true)
		for endpoint: Vector2 in [start, finish]:
			var cap := axis.orthogonal() * 3.0
			draw_line(endpoint - cap, endpoint + cap, tint, 1.5, true)

func _draw_tower(tower: TowerInstance) -> void:
	var spot := _center(Vector2(tower.cell))
	var definition := tower.definition
	var tint := Palette.tower_color(definition)
	var bracket := Rect2(spot - Vector2(20, 20), Vector2(40, 40))
	if tower == _selected or (_preview_upgrade and tower.cell == _hovered):
		draw_rect(bracket, Palette.ACCENT, false)
	_glyph(spot, definition.entry.word.left(1), 27, tint)
	var enchantment_count := 0
	for word: Dictionary in _session.board_words:
		if word["members"].has(tower.cell):
			enchantment_count += 1
	if enchantment_count > 1:
		draw_circle(spot + Vector2(WORD_OFFSET, WORD_OFFSET), 3.0, Palette.WORD, true, -1.0, true)

func _draw_combat(combat: CombatRuntime) -> void:
	for attack: CombatRuntime.Attack in combat.attacks:
		var tint := Palette.effect_color(attack.effect)
		tint.a = clampf(attack.ttl * 7.0, 0.0, 1.0)
		var start := _center(attack.start)
		var finish := _center(attack.end)
		if attack.radius > 0.0:
			_draw_ring(start, CELL * attack.radius, tint)
		elif attack.delivery == "beam":
			draw_line(start, finish, tint, 1.5, true)
		else:
			var progress := clampf(1.0 - attack.ttl / 0.19, 0.0, 1.0)
			_glyph(start.lerp(finish, progress), "*", 17, tint)
	for enemy: CombatRuntime.Enemy in combat.enemies:
		var spot := _center(enemy.position)
		var tint := Palette.DANGER
		if enemy.status.poison > 0.0:
			tint = Palette.effect_color("poison")
		elif enemy.status.burn > 0.0:
			tint = Palette.effect_color("burn")
		elif enemy.status.stun > 0.0:
			tint = Palette.effect_color("stun")
		elif enemy.status.slow > 0.0:
			tint = Palette.effect_color("slow")
		var symbol := "#" if enemy.kind == "tank" else ("x" if enemy.kind == "runner" else "o")
		draw_rect(Rect2(spot - Vector2(8, 10), Vector2(16, 20)), Palette.BG)
		_glyph(spot, symbol, 23, tint)
		var health := clampf(enemy.hp / enemy.max_hp, 0.0, 1.0)
		draw_line(spot + Vector2(-8, -13), spot + Vector2(-8 + 16 * health, -13), tint, 1.0)

func _glyph(spot: Vector2, symbol: String, font_size: int, tint: Color) -> void:
	var baseline := (FONT.get_ascent(font_size) - FONT.get_descent(font_size)) * 0.5
	var width := FONT.get_string_size(symbol, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	draw_string(FONT, spot + Vector2(-width * 0.5, baseline), symbol,
		HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, tint)

func _draw_ring(spot: Vector2, radius: float, tint: Color) -> void:
	var count := maxi(8, roundi(TAU * radius / 12.0))
	for index: int in count:
		var point := spot + Vector2.from_angle(float(index) * TAU / count) * radius
		if Rect2(Vector2.ZERO, BOARD_SIZE).has_point(point):
			draw_circle(point, 1.0, tint)
