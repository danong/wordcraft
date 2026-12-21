extends Control

const Motion := preload("res://src/presentation/motion.gd")
const Ink := preload("res://src/presentation/ink.gd")

const Session := preload("res://src/session.gd")
const CombatRuntime := preload("res://src/combat.gd")
const Palette := preload("res://src/ui_theme.gd")
const Level := preload("res://src/level_definition.gd")
const FONT := Palette.FONT
const CELL := 50.0
const INITIALS := preload("res://assets/initials.png")
const Scorch := preload("res://src/scorched_paper.gd")
const Press := preload("res://src/word_press.gd")

const Feedback := preload("res://src/combat_feedback.gd")
const CoverageLayer := preload("res://src/coverage_layer.gd")
var preview_influence: ElementalInfluence
var tutorial_lesson := -1
var zoom := 1.0
var map_rect := Rect2()
var pan_clearance := 0.0
var _coverage: Dictionary[Color, CoverageLayer] = {}
var _track_level: Level
var _tracks: Array[PackedVector2Array] = []
var _band: ImageTexture
var _fields: Dictionary[Color, CoverageLayer] = {}
var _changes := {}
var _wash := preload("res://src/influence_wash.gd").new()
var _scorch := Scorch.new()
var _press := Press.new()


var feedback := Feedback.new()
var _session: Session
var _hovered := Vector2i(-1, -1)
var _selected: TowerInstance
var _preview_letter := ""
var _preview_upgrade := false
var _preview_ink := Palette.ACCENT
var _preview_range := 0.0
var _preview_words: Array[Dictionary] = []
var _core_flash := 0.0
var reduced_motion := false
var _board_size := Vector2.ZERO
var _display_scale := 1.0
var _text_density := 1.0

func navigate(anchor: Vector2, factor: float, shift: Vector2) -> void:
	var previous := zoom
	zoom = clampf(previous * factor, 1.0, 2.5)
	if zoom < 1.01:
		zoom = 1.0
	elif zoom > 2.48:
		zoom = 2.5
	_frame(anchor + shift - (anchor - map_rect.position) * (zoom / previous))

func _frame(origin: Vector2) -> void:
	var extent := _board_size * _display_scale * zoom
	var slack := size - extent
	# At Fit the margins center the grid. Zooming lets either edge clear the card.
	var margin := ((size - _board_size * _display_scale) / 2).max(Vector2.ZERO)
	margin.x = maxf(margin.x, pan_clearance * smoothstep(1.0, 1.5, zoom))
	map_rect = Rect2(origin.clamp(slack - margin, margin), extent)
	_wash.frame(map_rect, CELL * _display_scale * zoom)
	_press.position = map_rect.position
	_press.size = extent
	var padded := map_rect.grow(CELL * _display_scale * zoom)
	_scorch.position = padded.position
	_scorch.size = padded.size
	queue_redraw()

func _init() -> void:
	add_child(_wash)
	add_child(_scorch)
	add_child(_press)
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	size_flags_horizontal = SIZE_SHRINK_BEGIN
	clip_contents = true
	mouse_filter = MOUSE_FILTER_IGNORE

func update_view(session: Session, hovered: Vector2i, selected: TowerInstance,
		preview_letter: String, preview_range: float, preview_words: Array[Dictionary],
		preview_upgrade: bool, core_flash: float, preview_ink := Palette.ACCENT) -> void:
	_session = session
	_wash.update(session.towers, session.level.size, 1.0 if reduced_motion else _spread)
	_scorch.set_level(session.level)
	_press.set_words(session.board_words, session.level.size)
	_hovered = hovered
	_selected = selected
	_preview_letter = preview_letter
	_preview_upgrade = preview_upgrade
	_preview_ink = preview_ink
	_preview_range = preview_range
	_preview_words = preview_words
	_core_flash = core_flash
	queue_redraw()

func fit(board_dimensions: Vector2i, available: Vector2) -> void:
	var focus := (size / 2 - map_rect.position) / (_display_scale * zoom)
	_board_size = Vector2(board_dimensions) * CELL
	size = available.max(Vector2.ONE)
	_display_scale = minf(size.x / _board_size.x, size.y / _board_size.y)
	_frame(size / 2 - focus * _display_scale * zoom)

func cell_at(point: Vector2) -> Vector2i:
	if not Rect2(Vector2.ZERO, size).has_point(point) or not map_rect.has_point(point):
		return Vector2i(-1, -1)
	return Vector2i(((point - map_rect.position) / (_display_scale * zoom * CELL)).floor())

func cell_center(cell: Vector2) -> Vector2:
	return map_rect.position + _center(cell) * _display_scale * zoom

func _center(cell: Vector2) -> Vector2:
	return (cell + Vector2(0.5, 0.5)) * CELL

func draw_paper(canvas: Control) -> void:
	var bounds := map_rect
	bounds.position += global_position - canvas.global_position
	var step := _display_scale * zoom * CELL
	if step <= 0:
		return
	canvas.draw_rect(Rect2(Vector2.ZERO, canvas.size), Color("#faf7ed"))
	var interior := bounds.grow(1)
	var y := fposmod(bounds.position.y, step)
	while y < canvas.size.y:
		var x := fposmod(bounds.position.x, step)
		while x < canvas.size.x:
			if not interior.has_point(Vector2(x, y)):
				canvas.draw_rect(Rect2(x, y, 2, 2), Color(Palette.GRID, 0.25))
			x += step
		y += step
	if zoom > 1.0:
		return
	for corner: Vector2 in [bounds.position, bounds.end, Vector2(bounds.end.x, bounds.position.y), Vector2(bounds.position.x, bounds.end.y)]:
		var direction := (bounds.get_center() - corner).sign()
		canvas.draw_line(corner, corner + Vector2(direction.x * 16, 0), Palette.TRACK, 2)
		canvas.draw_line(corner, corner + Vector2(0, direction.y * 16), Palette.TRACK, 2)

func _draw() -> void:
	if _session == null:
		return
	var scale_factor := _display_scale * zoom
	# Bound font atlas variants during continuous pinch gestures.
	var pixels := get_screen_transform().get_scale().x * scale_factor
	_text_density = maxf(1.0, ceilf(pixels * 2) / 2)
	draw_set_transform(map_rect.position, 0.0, Vector2.ONE * scale_factor)
	if tutorial_lesson == 0:
		for y in _session.level.size.y:
			for x in _session.level.size.x:
				var cell := Vector2i(x, y)
				if _session.buildable(cell):
					draw_rect(Rect2(Vector2(cell) * CELL, Vector2.ONE * CELL),
						Color(Palette.ACCENT, 0.075))
	_draw_grid()
	_draw_coverage()
	_draw_terrain()
	_draw_fields(_session.combat)
	_draw_tracks()
	_draw_reactions()
	if _preview_range > 0.0:
		_draw_ring(_center(Vector2(_hovered)), CELL * _preview_range, _preview_ink)
	_draw_words(_session.board_words, false)
	_draw_words(_preview_words, true)
	if preview_influence and preview_influence.radius > 0:
		_draw_source(_center(_hovered), CELL * preview_influence.radius,
			Ink.color(preview_influence.element), true)
	if not _preview_letter.is_empty():
		_glyph(_center(Vector2(_hovered)), _preview_letter, 27, _preview_ink)
	for tower: TowerInstance in _session.towers:
		_draw_tower(tower)
	_draw_combat(_session.combat)

func remember_elements() -> void:
	_changes.clear()
	for tower in _session.towers:
		if tower.definition.elemental_rules:
			var active := tower.effective_configuration.behaviors[0].behavior
			_changes[tower.cell] = [active.element,active.special]

var _stamp: Tween
var _stamp_cell: Vector2i
var _spread := 1.0

func impress(cell: Vector2i) -> void:
	if reduced_motion:
		return
	if _stamp:
		_stamp.kill()
	_stamp_cell = cell
	_spread = 0.0
	_stamp = create_tween()
	_stamp.tween_method(_print_tile, 0.0, 1.0, Motion.IMPRESSION)

func _print_tile(progress: float) -> void:
	_spread = progress
	_wash.spread(1.0 if reduced_motion else progress)
	queue_redraw()

func _draw_grid() -> void:
	var ruling := Color(Palette.RULE, 0.19 if _session.can_build() else 0.11)
	for x in _session.level.size.x + 1:
		draw_line(Vector2(x * CELL, 0), Vector2(x * CELL, _board_size.y), ruling, -1.0)
	for y in _session.level.size.y + 1:
		draw_line(Vector2(0, y * CELL), Vector2(_board_size.x, y * CELL), ruling, -1.0)
	for y: int in range(1, _session.level.size.y):
		for x: int in range(1, _session.level.size.x):
			draw_rect(Rect2(Vector2(x, y) * CELL - Vector2.ONE, Vector2(2, 2)), Color(Palette.TRACK, 0.35))
	if _session.can_build() and _session.buildable(_hovered):
		var cell := Rect2(Vector2(_hovered) * CELL + Vector2(2, 2), Vector2.ONE * (CELL - 4))
		draw_rect(cell, Palette.WASH)
		var blocked := not _session.can_afford_construction()
		draw_rect(cell, Palette.DANGER if blocked else Palette.TRACK, false)

func _draw_terrain() -> void:
	for y: int in _session.level.size.y:
		for x: int in _session.level.size.x:
			var tile := _session.level.terrain_at(Vector2i(x, y))
			var center := _center(Vector2(x, y))
			if tile in Level.ENHANCEMENTS:
				var pigment := Palette.WORD
				match tile:
					Level.Terrain.BURN: pigment = Palette.BURN
					Level.Terrain.PSN: pigment = Palette.POISON
					Level.Terrain.RNG, Level.Terrain.SPD: pigment = Palette.ACCENT
				_glyph(center + Vector2(0, -20), Level.terrain_label(tile), 10, pigment)

# Stamp round caps and axis-aligned spans into one opaque plate, including
# shared branches. Phase changes only retint the finished impression.
func _prepare_tracks() -> void:
	_track_level = _session.level
	_tracks.clear()
	var caps := []
	var spans: Array[Rect2i] = []
	const HALF := 7
	for index in _track_level.route_count:
		var points := _track_level.route_at(index)
		for i in points.size():
			var point := _center(points[i])
			points[i] = point
			caps.append(Vector3(point.x, point.y, HALF))
			if i > 0:
				var span := Rect2i(Vector2i(points[i - 1]), Vector2i(point - points[i - 1])).abs()
				spans.append(span.grow_individual(HALF, 0, HALF, 0)
					if span.size.x == 0 else span.grow_individual(0, HALF, 0, HALF))
		_tracks.append(points)
	var mask := CoverageLayer._mask(Vector2i(_board_size), caps)
	for span in spans:
		mask.fill_rect(span, Color.WHITE)
	_band = ImageTexture.create_from_image(mask)

func _draw_tracks() -> void:
	if _track_level != _session.level:
		_prepare_tracks()
	var active := _session.combat.active
	draw_texture(_band, Vector2.ZERO,
		Color(Palette.BURN, 0.13) if active else Color(Palette.WORD, 0.09))
	var ink := Palette.INK if active else Palette.MUTED
	ink = ink.lerp(Palette.ACCENT, feedback.clear_time * 2 if not reduced_motion else 0.0)
	# Draw the pen stroke in viewport units so its antialias fringe stays narrow.
	var magnification := _display_scale * zoom
	draw_set_transform(map_rect.position)
	var transform := Transform2D.IDENTITY.scaled(Vector2.ONE * magnification)
	for track in _tracks:
		draw_polyline(transform * track, ink, 1.8 * magnification, true)
	draw_set_transform(map_rect.position, 0.0, Vector2.ONE * magnification)
	var visited_edges: Dictionary = {}
	var incoming: Dictionary[Vector2, int] = {}
	var outgoing: Dictionary[Vector2, int] = {}
	var entries: Dictionary[Vector2, Vector2] = {}
	var exits: Dictionary[Vector2, bool] = {}
	for route_index: int in _session.level.route_count:
		var route := _session.level.route_at(route_index)
		exits[route[-1]] = true
		entries[route[0]] = (route[1] - route[0]).normalized()
		for index: int in range(1, route.size()):
			var before := route[index - 1]
			var after := route[index]
			var edge := Vector4(before.x, before.y, after.x, after.y)
			if visited_edges.has(edge):
				continue
			visited_edges[edge] = true
			incoming[after] = incoming.get(after, 0) + 1
			outgoing[before] = outgoing.get(before, 0) + 1
			var start := _center(before)
			var end := _center(after)
			if index % 3 == 2:
				_arrow(start.lerp(end, 0.60), (end - start).normalized(), Palette.TRACK)
	var entry_number := 0
	for cell: Vector2 in entries:
		var entry := _center(cell)
		entry_number += 1
		var direction := entries[cell]
		if not active:
			var flag := entry + Vector2(0, 15 if direction.y < 0 else -11)
			draw_line(entry, flag, Palette.ACCENT, 2, true)
			draw_colored_polygon(PackedVector2Array([
				flag + Vector2(-1, -10), flag + Vector2(20, -10), flag + Vector2(16, -2),
				flag + Vector2(20, 6), flag + Vector2(-1, 6)]), Palette.ACCENT)
			_glyph(flag + Vector2(8, -2), str(entry_number), 13, Palette.SURFACE)
		_arrow(entry + direction * 9, direction, Palette.ACCENT)
	for cell: Vector2 in incoming:
		if incoming[cell] > 1 or outgoing.get(cell, 0) > 1:
			draw_circle(_center(cell), 5.0, Palette.TRACK, true, -1.0, true)
			draw_circle(_center(cell), 2.0, Palette.BG, true, -1.0, true)
	var tint := Palette.DANGER if _core_flash > 0.0 else Palette.ACCENT
	if not reduced_motion:
		tint = tint.lerp(Palette.INK, feedback.clear_time * 2)
	for exit: Vector2 in exits:
		var core := _center(exit)
		if _core_flash > 0:
			Palette.bleed(self, core, 34 - 35 * _core_flash, Color(tint, _core_flash * 0.5))
			draw_arc(core, 18 + (0.42 - _core_flash) * 55, 0, TAU, 48, Color(tint, _core_flash * 2), 2, true)
		draw_circle(core, 17, Palette.SURFACE, true, -1, true)
		draw_arc(core, 16, 0, TAU, 40, tint, 1.5, true)
		draw_circle(core, 13, tint, true, -1, true)
		draw_texture_rect(Ink.BOOK, Rect2(core - Vector2.ONE * 10, Vector2.ONE * 20), false, Palette.SURFACE)
		var below := Vector2i(exit) + Vector2i.DOWN
		var crowded := _session.level.terrain_at(below) in Level.ENHANCEMENTS
		var above := below.y >= _session.level.size.y or (crowded and exit.y > 0)
		var label_offset := -23.0 if above else 23.0
		label_offset = clampf(label_offset, 6 - core.y, _board_size.y - core.y - 6)
		_track_label(core + Vector2(0, label_offset), "Core", tint)

func _track_label(spot: Vector2, caption: String, tint: Color) -> void:
	var half_width := FONT.get_string_size(caption, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x * 0.5
	spot.x = clampf(spot.x, half_width, maxf(half_width, _board_size.x - half_width))
	_glyph(spot, caption, 11, tint)

func _arrow(spot: Vector2, direction: Vector2, tint: Color) -> void:
	var side := direction.orthogonal() * 4.0
	var back := spot - direction * 5.0
	draw_polyline(PackedVector2Array([back + side, spot + direction * 2.0, back - side]), tint, 1.5, true)

func _draw_words(words: Array[Dictionary], prospective: bool) -> void:
	for word in words:
		var cells: Array[Vector2i] = word["members"]
		if prospective:
			var axis := Vector2(word["axis"])
			var offset := Vector2(0, 15) if axis == Vector2.RIGHT else Vector2(20, 0)
			var start := _center(cells.front()) + offset - axis * 18.0
			var finish := _center(cells.back()) + offset + axis * 18.0
			draw_dashed_line(start, finish, Color(Palette.WORD, 0.8), 1.5, 4.0, true, true)
		elif not reduced_motion and cells.has(_stamp_cell) and _spread < 1:
			for i in cells.size():
				var phase := absf(_spread * cells.size() - i - 0.5)
				if phase < 0.7:
					Palette.bleed(self, _center(cells[i]), 22, Color(Palette.WORD, 0.36 * (1 - phase)))

func _draw_coverage() -> void:
	if _board_size == Vector2.ZERO:
		return
	var groups := {}
	for tower in _session.towers:
		var spot := _center(Vector2(tower.cell))
		var ink := tower.configuration.influence
		if ink and (tower == _selected or tower.cell == _hovered):
			if ink.radius > 0:
				_draw_source(spot, CELL * ink.radius, Ink.color(ink.element), true)
			if tower == _selected and _hovered != tower.cell and _preview_range == 0.0:
				var attack := tower.effective_configuration.behaviors[0]
				_draw_ring(spot, CELL * attack.parameters.reach, Ink.color(ink.element))
		for resolved in tower.effective_configuration.behaviors:
			if not ink and resolved.behavior.delivery == "aura":
				var tint := Palette.behavior_color(resolved.behavior)
				_add_circle(groups, tint, spot, CELL * resolved.parameters.reach)
		for resolved in tower.configuration.behaviors:
			if TowerConfiguration.is_support(resolved):
				_add_circle(groups, Palette.ACCENT, spot, CELL * resolved.parameters.radius)
	# Include the preview in the fill union, but keep its exact boundary independent.
	var preview := Vector3.ZERO
	if _preview_range > 0.0:
		var center := _center(Vector2(_hovered))
		preview = Vector3(center.x, center.y, CELL * _preview_range)
		groups.get_or_add(_preview_ink, [])
	for tint: Color in _coverage.keys():
		if not groups.has(tint):
			_coverage.erase(tint)
	for tint: Color in groups:
		var support := tint == Palette.ACCENT
		if not _coverage.has(tint):
			_coverage[tint] = CoverageLayer.new()
		var layer := _coverage[tint]
		layer.update(Vector2i(_board_size), groups[tint],
			preview if tint == _preview_ink else Vector3.ZERO)
		draw_texture(layer.texture, Vector2.ZERO, Color(tint, 0.055 if support else 0.042))
		for circle: Vector3 in groups[tint]:
			if circle == preview and not support:
				continue
			var spot := Vector2(circle.x, circle.y)
			if spot == _center(Vector2(_hovered)) or (_selected != null and spot == _center(Vector2(_selected.cell))):
				_draw_source(spot, circle.z, tint, support)

func _add_circle(groups: Dictionary, tint: Color, spot: Vector2, radius: float) -> void:
	var circle := Vector3(spot.x, spot.y, radius)
	var circles: Array = groups.get_or_add(tint, [])
	if not circles.has(circle):
		circles.append(circle)

func _draw_source(spot: Vector2, radius: float, tint: Color, support: bool) -> void:
	if not support:
		draw_arc(spot, radius, 0, TAU, 96, Color(tint, 0.72), 1.25, true)
		return
	var steps := maxi(12, roundi(TAU * radius / 14))
	for i in steps:
		draw_arc(spot, radius, TAU * i / steps, TAU * (i + 0.625) / steps, 4,
			Color(tint, 0.85), 1.5, true)
	for ally in _session.towers:
		var target := _center(Vector2(ally.cell))
		if target == spot or spot.distance_squared_to(target) > radius * radius:
			continue
		for side in [-1, 1]:
			var corner := target + Vector2(17 * side, -10)
			draw_line(corner, corner + Vector2(-5 * side, 0), tint, 2)
			draw_line(corner, corner + Vector2(0, 5), tint, 2)

func _draw_tower(tower: TowerInstance) -> void:
	var spot := _center(Vector2(tower.cell))
	var definition := tower.definition
	var tint := Palette.tower_color(definition)
	if definition.elemental_rules:
		tint = Palette.behavior_color(tower.effective_configuration.behaviors[0].behavior)
	if tower.cell == _stamp_cell and not reduced_motion and _spread < 0.45:
		spot.y += sin(PI * _spread / 0.45) * 2.0
	if tower.cell == _stamp_cell and _spread < 1 and not reduced_motion:
		Palette.bleed(self, spot, 12 + 17 * _spread, Color(tint, 0.32 * (1 - _spread)))
	if tower == _selected or (_preview_upgrade and tower.cell == _hovered):
		var frame := Palette.ACCENT
		frame.a = 0.8
		for side in [-1.0, 1.0]:
			var x: float = spot.x + side * 21.0
			draw_line(Vector2(x, spot.y - 11), Vector2(x, spot.y + 11), frame, 1.5, true)
			draw_line(Vector2(x, spot.y - 11), Vector2(x - side * 4, spot.y - 11), frame, 1.5, true)
			draw_line(Vector2(x, spot.y + 11), Vector2(x - side * 4, spot.y + 11), frame, 1.5, true)
	var initial := spot - Vector2(0, 2)
	if feedback.flashes.has(tower.cell) and not reduced_motion:
		var flash := feedback.flashes[tower.cell]
		var strength := 1.0 - flash.age / 0.12
		tint = tint.lerp(Palette.effect_color(flash.effect).lightened(0.35), strength)
		initial.y -= sin(strength * PI) * 2
		Palette.bleed(self, spot, 16 + 10 * (1 - strength), Color(tint, strength * 0.28))
	if tutorial_lesson == 3:
		draw_rect(Rect2(initial - Vector2(19, 14), Vector2(38, 28)), Color(Palette.GOLD, 0.4))
	var enhanced := _session.level.terrain_at(tower.cell) in Level.ENHANCEMENTS
	_draw_initial(initial, definition.entry.word, tint, enhanced)
	if definition.elemental_rules:
		var behavior := tower.effective_configuration.behaviors[0].behavior
		if not reduced_motion and _spread < 1 and _changes.get(tower.cell) != [behavior.element,behavior.special]:
			var radius := 30 if behavior.special else 21
			Palette.bleed(self, spot, radius * _spread, Color(tint, 0.42 * (1 - _spread)))
	var tower_word := definition.entry.word
	var label_size := 10
	while label_size > 6 and FONT.get_string_size(tower_word, HORIZONTAL_ALIGNMENT_LEFT, -1, label_size).x > CELL - 4.0:
		label_size -= 1
	var width := FONT.get_string_size(tower_word, HORIZONTAL_ALIGNMENT_LEFT, -1, label_size).x
	var label_tint := Palette.INK
	_text(FONT, spot + Vector2(-minf(width, CELL - 4.0) * 0.5, 24),
		tower_word, label_size, label_tint, CELL - 4.0)
	if tower.upgrades.count(null) < tower.upgrades.size():
		for index in tower.upgrades.size():
			var tab := Rect2(spot + Vector2(index * 10 - 13, 13), Vector2(6, 3))
			var installed := tower.upgrades[index] != null
			draw_rect(tab, Palette.ACCENT if installed else Palette.GRID, installed)

func _draw_initial(spot: Vector2, word: String, tint: Color, enhanced: bool) -> void:
	# Upper plate carries tintable ink, lower plate adds the paper relief.
	var index := word.unicode_at(0) - 65
	var source := Rect2(Vector2(index % 8, floori(index / 8.0)) * 224, Vector2.ONE * 224)
	var side := 41.0 if enhanced else 50.0
	var center := spot + Vector2(0, 2 if enhanced else 0)
	var target := Rect2(center - Vector2(0.5, 0.54) * side, Vector2.ONE * side)
	draw_texture_rect_region(INITIALS, target, source, tint.darkened(0.12))
	source.position.y += INITIALS.get_height() * 0.5
	draw_texture_rect_region(INITIALS, target, source)

func _draw_fields(combat: CombatRuntime) -> void:
	var groups := {}
	for field: CombatRuntime.GroundField in combat.fields:
		var effect := MechanicPresentation.behavior_effect(field.resolved.behavior)
		var pigment := Palette.effect_color(effect)
		if field.reaction != "":
			pigment = Ink.color(Ink.PLATES[field.reaction][0])
		_add_circle(groups, pigment, _center(field.position),
			CELL * field.resolved.parameters.radius)
	for tint: Color in _fields.keys():
		if not groups.has(tint):
			_fields.erase(tint)
	for tint: Color in groups:
		if not _fields.has(tint):
			_fields[tint] = CoverageLayer.new()
		var layer := _fields[tint]
		layer.update(Vector2i(_board_size), groups[tint])
		draw_texture(layer.texture, Vector2.ZERO, Color(tint, 0.13))
	var printed: Array[CombatRuntime.GroundField] = []
	for field: CombatRuntime.GroundField in combat.fields:
		var effect := MechanicPresentation.behavior_effect(field.resolved.behavior)
		if field.reaction != "":
			var overlap := false
			for other in printed:
				if other.reaction == field.reaction and other.position.distance_to(field.position) < 1.8:
					overlap = true
					break
			if not overlap:
				printed.append(field)
				var ink := Ink.color(Ink.PLATES[field.reaction][0])
				Palette.bleed(self, _center(field.position), CELL * 0.8, Color(ink, 0.16))
			continue
		Ink.status(self, _center(field.position) + Vector2(0, 18), 9, effect, Palette.effect_color(effect))

func _draw_combat(combat: CombatRuntime) -> void:
	for shot in feedback.shots:
		var attack := shot.attack
		if shot.age < 0 and not reduced_motion:
			continue
		var progress := clampf(shot.age / shot.duration, 0, 1)
		var ttl := shot.duration - shot.age
		if attack.delivery == "coins":
			if not combat.active or reduced_motion:
				continue
			var coin_tint := Palette.WORD
			coin_tint.a = clampf(ttl * 3.0, 0.0, 1.0)
			var spot := _center(attack.start) + Vector2(0, -25.0 + 10.0 * minf(ttl, 1.0))
			_glyph(spot, attack.effect, 15, coin_tint)
			continue
		var tint := Ink.color(attack.element) if attack.element else Palette.effect_color(attack.effect)
		tint.a = clampf(ttl * 9.0, 0.0, 1.0)
		var start := _center(attack.start)
		var finish := _center(attack.end)
		if attack.delivery == "aura" and _session.level.balance.influence:
			var reach := CELL * attack.radius
			var ripple: float = reach if reduced_motion else reach * (1.0 - pow(1.0 - progress, 3.0))
			draw_arc(start, ripple, 0, TAU, 96, Color(tint, tint.a * 0.63), 1.6, true)
			if not reduced_motion:
				draw_arc(start, ripple * 0.94, 0, TAU, 96, Color(tint, tint.a * 0.19), 4, true)
		elif attack.radius > 0.0:
			var radius := CELL * attack.radius
			var spread: float = 1.0 if reduced_motion else 1.0 - pow(1.0 - progress, 3)
			var density := 0.24 if attack.delivery == "splash" else 0.17
			Palette.bleed(self, start, radius * spread, Color(tint, density * tint.a))
		elif attack.delivery == "beam":
			draw_line(start, finish, Color(tint, tint.a * 0.24), 6, true)
			draw_line(start, finish, tint.darkened(0.2), 1.5, true)
		elif attack.delivery == "chain":
			var side := (finish - start).normalized().orthogonal() * 5.0
			var arc := PackedVector2Array([start, start.lerp(finish, 0.33) + side,
				start.lerp(finish, 0.67) - side, finish])
			draw_polyline(arc, tint, 1.5, true)
		elif attack.delivery in ["knockback", "pull", "rewind"]:
			draw_dashed_line(start, finish, tint, 1.5, 4.0, true, true)
			_arrow(start.lerp(finish, 0.55), start.direction_to(finish), tint)
		else:
			if reduced_motion:
				draw_circle(finish, 4, tint, true, -1, true)
			elif attack.delivery == "swarm":
				var side := start.direction_to(finish).orthogonal()
				for i in 3:
					var t := clampf(progress * 1.25 - i * 0.1, 0, 1)
					var bend := (i - 1) * 9 + (attack.sequence - 1) * 15
					draw_circle(start.lerp(finish, t) + side * sin(t * PI) * bend, 2.4 - i * 0.4, tint)
			else:
				var head := start.lerp(finish, progress)
				var wing := (finish - start).normalized().orthogonal() * 2
				var tail := start.lerp(finish, maxf(0, progress - 0.17))
				if head.distance_squared_to(tail) > 0.01:
					draw_colored_polygon(PackedVector2Array([tail, head + wing, head - wing]), Color(tint, tint.a * 0.55))
				Palette.bleed(self, head, 7, Color(tint, tint.a * 0.24))
				if start != finish:
					Ink.drop(self, head, 3.2, start.direction_to(finish), tint)
				else:
					draw_circle(head, 3, tint)
	feedback.draw_impacts(self, CELL, reduced_motion)
	for enemy: CombatRuntime.Enemy in combat.enemies:
		_draw_enemy(enemy)

func _draw_enemy(enemy: CombatRuntime.Enemy) -> void:
	var spot := _center(enemy.position)
	var status := enemy.status
	Ink.creature(self, spot, enemy, not reduced_motion and status.freeze <= 0 and status.stun <= 0)
	if _session.level.balance.elemental:
		_health(enemy, spot, Palette.INK)
		return
	var durations: Dictionary[String, float] = {
		"root": status.root,
		"slow": maxf(status.slow, status.chill) if status.freeze <= 0.0 else 0.0,
		"burn": status.burn,
		"poison": status.poison,
		"bleed": status.bleed,
		"wet": status.wet,
		"oil": status.oil,
		"vulnerability": status.vulnerability,
		"sunder": status.sunder,
		"contagion": status.contagion,
		"volatile": status.volatile_time,
	}
	var active: Array[String] = []
	for effect: String in durations:
		if durations[effect] > 0.0:
			active.append(effect)
	var tint := Palette.DANGER if active.is_empty() else Palette.effect_color(active[0])
	_health(enemy, spot, tint)
	for offset: int in range(0, active.size(), 5):
		var count := mini(5, active.size() - offset)
		var row := spot + Vector2(-5.0 * (count - 1), 19 + 10 * floori(offset / 5.0))
		for column: int in count:
			var effect := active[offset + column]
			Ink.status(self, row + Vector2(column * 10, 0), 5, effect,
				Palette.effect_color(effect))

func _glyph(spot: Vector2, symbol: String, font_size: int, tint: Color) -> void:
	var face := Palette.DISPLAY if font_size == 27 else FONT
	var baseline := (face.get_ascent(font_size) - face.get_descent(font_size)) * 0.5
	var width := face.get_string_size(symbol, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	_text(face, spot + Vector2(-width * 0.5, baseline), symbol, font_size, tint)

func _text(face: Font, point: Vector2, value: String, font_size: int, tint: Color,
		width := -1.0) -> void:
	draw_string(face, point, value, HORIZONTAL_ALIGNMENT_LEFT, width, font_size, tint,
		TextServer.JUSTIFICATION_WORD_BOUND | TextServer.JUSTIFICATION_KASHIDA,
		TextServer.DIRECTION_AUTO, TextServer.ORIENTATION_HORIZONTAL, _text_density)

func _draw_ring(spot: Vector2, radius: float, tint: Color) -> void:
	draw_arc(spot, radius, 0, TAU, 144, Color(tint, 0.46), 1.2, true)

func _health(enemy: CombatRuntime.Enemy, spot: Vector2, tint: Color) -> void:
	var hit := feedback.hits.get(enemy) as Feedback.Hit
	var health := clampf(enemy.hp / enemy.max_hp, 0.0, 1.0)
	var bar := spot + Vector2(-9, -16)
	draw_line(bar, bar + Vector2(18, 0), Palette.LINE, 3)
	if hit != null and not reduced_motion:
		var trail := minf(1, health + hit.fraction * (1 - hit.age / 0.26))
		draw_line(bar, bar + Vector2(18 * trail, 0), Palette.INK, 2)
	draw_line(bar, bar + Vector2(18 * health, 0), tint, 2)

func _draw_reactions() -> void:
	for bloom in feedback.blooms:
		var event := bloom.event
		var t := 0.45 if reduced_motion else bloom.age / Feedback.DURATION
		var origin := _center(event.origin)
		var pigment := Ink.color(Ink.PLATES[event.id][0])
		if event.id == "swirl":
			pigment = Ink.color(event.incoming if event.previous == "wind" else event.previous)
		for target in event.targets:
			var end := _center(target)
			draw_line(origin, origin.lerp(end,minf(1,t*3)),Color(pigment,0.7*(1-t)),2,true)
		if event.id in ["steam", "growth"]:
			origin.y -= 16 + t * 14
		Ink.flourish(self, origin, 24, event.id, t, pigment)
