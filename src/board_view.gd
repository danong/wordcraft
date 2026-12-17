extends Control

const Motion := preload("res://src/presentation/motion.gd")
const Ink := preload("res://src/presentation/ink.gd")

const Session := preload("res://src/session.gd")
const CombatRuntime := preload("res://src/combat.gd")
const Palette := preload("res://src/ui_theme.gd")
const Level := preload("res://src/level_definition.gd")
const FONT := Palette.FONT
const CELL := 50.0
const WORD_OFFSET := 14.0

const Feedback := preload("res://src/combat_feedback.gd")
const CoverageLayer := preload("res://src/coverage_layer.gd")
var _coverage: Dictionary[Color, CoverageLayer] = {}
var _track_level: Level
var _tracks: Array[PackedVector2Array] = []
var _band: ImageTexture
var _fields: Dictionary[Color, CoverageLayer] = {}
var _changes := {}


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

func _init() -> void:
	size_flags_horizontal = SIZE_SHRINK_BEGIN
	clip_contents = true
	mouse_filter = MOUSE_FILTER_IGNORE

func update_view(session: Session, hovered: Vector2i, selected: TowerInstance,
		preview_letter: String, preview_range: float, preview_words: Array[Dictionary],
		preview_upgrade: bool, core_flash: float, preview_ink := Palette.ACCENT) -> void:
	_session = session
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
	_board_size = Vector2(board_dimensions) * CELL
	_display_scale = minf(1.36, minf(available.x / _board_size.x, available.y / _board_size.y))
	custom_minimum_size = _board_size * _display_scale
	queue_redraw()

func cell_at(point: Vector2) -> Vector2i:
	if not Rect2(Vector2.ZERO, _board_size * _display_scale).has_point(point):
		return Vector2i(-1, -1)
	return Vector2i((point / (_display_scale * CELL)).floor())

func cell_center(cell: Vector2) -> Vector2:
	return _center(cell) * _display_scale

func _center(cell: Vector2) -> Vector2:
	return (cell + Vector2(0.5, 0.5)) * CELL

func _draw() -> void:
	if _session == null:
		return
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE * _display_scale)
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
	_stamp = create_tween()
	_stamp.tween_method(_print_tile, 0.0, 1.0, Motion.IMPRESSION)

func _print_tile(progress: float) -> void:
	_spread = progress
	queue_redraw()

func _draw_grid() -> void:
	var ruling := Color(Palette.RULE, 0.19 if _session.can_build() else 0.11)
	for x in _session.level.size.x + 1:
		draw_line(Vector2(x * CELL, 0), Vector2(x * CELL, _board_size.y), ruling)
	for y in _session.level.size.y + 1:
		draw_line(Vector2(0, y * CELL), Vector2(_board_size.x, y * CELL), ruling)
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
			if tile == Level.Terrain.BLOCKED:
				for offset in range(-32, 33, 7):
					var a := Vector2(maxi(-18, offset - 18), mini(18, offset + 18))
					draw_line(center + a, center + Vector2(a.y, a.x + sin(offset)), Color(Palette.TRACK, 0.42), 1.1, true)
				_glyph(center, "×", 16, Palette.TRACK)
			elif tile in Level.ENHANCEMENTS:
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
	for track in _tracks:
		draw_polyline(track, ink, 1.8, true)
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
		draw_rect(Rect2(entry - Vector2(8, 8), Vector2(16, 16)), Palette.BG)
		_arrow(entry, entries[cell], Palette.ACCENT)
		_track_label(entry + Vector2(4, -20), "IN %02d" % entry_number, Palette.MUTED)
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
		_glyph(core, "C", 17, Palette.SURFACE)
		var below := Vector2i(exit) + Vector2i.DOWN
		var crowded := _session.level.terrain_at(below) in Level.ENHANCEMENTS
		var above := below.y >= _session.level.size.y or (crowded and exit.y > 0)
		var label_offset := -23.0 if above else 23.0
		label_offset = clampf(label_offset, 6 - core.y, _board_size.y - core.y - 6)
		_track_label(core + Vector2(0, label_offset), "CORE", tint)

func _track_label(spot: Vector2, caption: String, tint: Color) -> void:
	var half_width := FONT.get_string_size(caption, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x * 0.5
	spot.x = clampf(spot.x, half_width, maxf(half_width, _board_size.x - half_width))
	_glyph(spot, caption, 11, tint)

func _arrow(spot: Vector2, direction: Vector2, tint: Color) -> void:
	var side := direction.orthogonal() * 4.0
	var back := spot - direction * 5.0
	draw_polyline(PackedVector2Array([back + side, spot + direction * 2.0, back - side]), tint, 1.5, true)

func _draw_words(words: Array[Dictionary], prospective: bool) -> void:
	var tint := Palette.WORD
	if prospective:
		tint.a *= 0.8
	else:
		tint.a *= 0.25
	for word: Dictionary in words:
		var cells: Array[Vector2i] = word["members"]
		var line_tint := tint
		if not prospective and ((_selected != null and cells.has(_selected.cell)) or cells.has(_hovered)):
			line_tint.a = 0.75
		var axis := Vector2(word["axis"])
		var offset := Vector2(0, 16) if axis == Vector2.RIGHT else Vector2(19, 0)
		var start := _center(Vector2(cells.front())) + offset - axis * 18.0
		var finish := _center(Vector2(cells.back())) + offset + axis * 18.0
		if prospective:
			draw_dashed_line(start, finish, line_tint, 1.5, 4.0, true, true)
		else:
			if not reduced_motion and cells.has(_stamp_cell) and _spread < 1:
				for i in cells.size():
					var phase := absf(_spread * cells.size() - i - 0.5)
					if phase < 0.7:
						draw_circle(_center(cells[i]), 22, Color(tint, 0.36 * (1 - phase)))
				finish = start.lerp(finish, _spread)
				line_tint.a = 0.9
			draw_line(start, finish, line_tint, 2, true)
		for endpoint: Vector2 in [start, finish]:
			var cap := axis.orthogonal() * 3.0
			draw_line(endpoint - cap, endpoint + cap, line_tint, 1.5, true)

func _draw_coverage() -> void:
	if _board_size == Vector2.ZERO:
		return
	var groups := {}
	for tower in _session.towers:
		var spot := _center(Vector2(tower.cell))
		for resolved in tower.effective_configuration.behaviors:
			if resolved.behavior.delivery == "aura":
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
		layer.update(Vector2i(_board_size), groups[tint], support,
			preview if tint == _preview_ink else Vector3.ZERO)
		draw_texture(layer.texture, Vector2.ZERO, Color(tint, 0.055 if support else 0.042))
		for edge in layer.edges:
			draw_polyline(edge, Color(tint, 0.28 if support else 0.19), 1.4, true)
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
	var tile := Rect2(spot - Vector2(17, 13), Vector2(34, 27))
	draw_rect(Rect2(tile.position + Vector2(1, 2), tile.size).grow(1), Color(Palette.INK, 0.15))
	draw_rect(tile.grow_individual(0, 0, 0, 2), Palette.LINE.darkened(0.19))
	draw_rect(tile, Palette.SURFACE.lerp(tint, 0.065))
	draw_rect(tile, Color(tint, 0.78), false)
	draw_rect(tile.grow(-2), Color(tint, 0.19), false)
	draw_line(tile.position + Vector2.ONE, tile.position + Vector2(33, 1), Color.WHITE)
	draw_line(tile.position, tile.position + Vector2(0, tile.size.y), Color(tint, 0.34), 1.5)
	if tower.cell == _stamp_cell and _spread < 1 and not reduced_motion:
		Palette.bleed(self, spot, 12 + 17 * _spread, Color(tint, 0.32 * (1 - _spread)))
		draw_line(tile.end - Vector2(34, 0), tile.end - Vector2(34 * (1 - _spread), 0), tint, 3)
	if tower == _selected or (_preview_upgrade and tower.cell == _hovered):
		var frame := Palette.ACCENT
		frame.a = 0.8
		for side in [-1.0, 1.0]:
			var x: float = spot.x + side * 21.0
			draw_line(Vector2(x, spot.y - 11), Vector2(x, spot.y + 11), frame, 1.5, true)
			draw_line(Vector2(x, spot.y - 11), Vector2(x - side * 4, spot.y - 11), frame, 1.5, true)
			draw_line(Vector2(x, spot.y + 11), Vector2(x - side * 4, spot.y + 11), frame, 1.5, true)
	var initial := spot - Vector2(0, 1)
	if feedback.flashes.has(tower.cell) and not reduced_motion:
		var flash := feedback.flashes[tower.cell]
		var strength := 1.0 - flash.age / 0.12
		tint = tint.lerp(Palette.effect_color(flash.effect).lightened(0.35), strength)
		initial.y -= sin(strength * PI) * 2
		Palette.bleed(self, spot, 16 + 10 * (1 - strength), Color(tint, strength * 0.28))
	_glyph(initial + Vector2(0.6, 0.8), definition.entry.word.left(1), 27, Color(tint, 0.22))
	_glyph(initial, definition.entry.word.left(1), 27, tint)
	if definition.elemental_rules:
		var behavior := tower.effective_configuration.behaviors[0].behavior
		if behavior.element != "physical":
			var badge := spot + Vector2(13,-9)
			draw_circle(badge, 6, Palette.SURFACE)
			Ink.mark(self, badge, 5, behavior.element)
		if not reduced_motion and _spread < 1 and _changes.get(tower.cell) != [behavior.element,behavior.special]:
			var radius := 30 if behavior.special else 21
			draw_arc(spot, radius * _spread, 0, TAU, 32, Color(tint, 1-_spread), 3, true)
	var tower_word := definition.entry.word
	var label_size := 10
	while label_size > 6 and FONT.get_string_size(tower_word, HORIZONTAL_ALIGNMENT_LEFT, -1, label_size).x > CELL - 4.0:
		label_size -= 1
	var width := FONT.get_string_size(tower_word, HORIZONTAL_ALIGNMENT_LEFT, -1, label_size).x
	var label_tint := Palette.INK
	draw_string(FONT, spot + Vector2(-minf(width, CELL - 4.0) * 0.5, 24), tower_word, HORIZONTAL_ALIGNMENT_LEFT, CELL - 4.0, label_size, label_tint)
	if tower.upgrades.count(null) < tower.upgrades.size():
		for index in tower.upgrades.size():
			var tab := Rect2(spot + Vector2(index * 10 - 13, 11), Vector2(6, 3))
			var installed := tower.upgrades[index] != null
			draw_rect(tab, Palette.ACCENT if installed else Palette.GRID, installed)
	var enchantment_count := 0
	for word: Dictionary in _session.board_words:
		if word["members"].has(tower.cell):
			enchantment_count += 1
	if enchantment_count > 1:
		draw_circle(spot + Vector2(WORD_OFFSET, WORD_OFFSET), 3.0, Palette.WORD, true, -1.0, true)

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
		layer.update(Vector2i(_board_size), groups[tint], true)
		draw_texture(layer.texture, Vector2.ZERO, Color(tint, 0.13))
		for edge in layer.edges:
			draw_polyline(edge, Color(tint, 0.65), 1.6, true)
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
				Ink.reaction(self, _center(field.position) + Vector2.DOWN * 22, 12, field.reaction, 0.45)
			continue
		_glyph(_center(field.position) + Vector2(0, 18), Palette.status_glyph(effect),
			16, Palette.effect_color(effect))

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
		if attack.radius > 0.0:
			var radius := CELL * attack.radius
			draw_arc(start, radius, 0, TAU, 72, Color(tint, tint.a * 0.65), 1.5, true)
			if not reduced_motion:
				Palette.bleed(self, start, radius * progress, Color(tint, (1 - progress) * 0.17))
				draw_arc(start, radius * (1 - (1 - progress) ** 3), 0, TAU, 64, Color(tint, 1 - progress), 3, true)
				if attack.delivery == "splash":
					draw_circle(start, radius, Color(tint, (1 - progress) * 0.15))
					for i in 10:
						var ray := Vector2.from_angle(i * TAU / 10) * radius
						draw_line(start + ray * progress, start + ray * (progress + 0.09), tint, 2)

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
			if reduced_motion and attack.element != "":
				draw_circle(finish, 4, tint)
			elif reduced_motion:
				_glyph(finish + Vector2(10, 0), ":" if attack.delivery == "swarm" else "*", 17, tint)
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
	if _session.level.balance.elemental:
		Ink.creature(self, spot, enemy, not reduced_motion and status.freeze <= 0 and status.stun <= 0)
		_health(enemy, spot, Palette.INK)
		return
	var durations: Dictionary[String, float] = {
		"freeze": status.freeze,
		"stun": status.stun,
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
	var symbol := "#" if enemy.kind == "tank" else ("x" if enemy.kind == "runner" else "o")
	draw_rect(Rect2(spot - Vector2(8, 10), Vector2(16, 20)), Palette.BG)
	var hit := feedback.hits.get(enemy) as Feedback.Hit
	if hit != null and hit.effect != "tick" and not reduced_motion:
		tint = tint.lerp(Palette.INK, maxf(0, 1 - hit.age * 9))
	if status.freeze > 0:
		draw_rect(Rect2(spot - Vector2(10, 11), Vector2(20, 22)), Palette.SLOW, false)
	if status.volatile_time > 0:
		var size := 2.0 if reduced_motion else 2.0 + sin(status.volatile_time * 10)
		draw_circle(spot + Vector2(11, -7), size, Palette.effect_color("volatile"))
	if not reduced_motion:
		for effect in ["burn", "poison"]:
			var remaining: float = durations[effect]
			if remaining > 0:
				var t := fposmod(remaining * 2, 1)
				draw_circle(spot + Vector2(10 if effect == "burn" else -10, t * 16 - 9), 1.6, Palette.effect_color(effect))
	_glyph(spot, symbol, 23, tint)
	_health(enemy, spot, tint)
	for offset: int in range(0, active.size(), 5):
		var count := mini(5, active.size() - offset)
		var row := spot + Vector2(-4.0 * (count - 1), 14 + 10 * floori(offset / 5.0))
		for column: int in count:
			var effect := active[offset + column]
			_glyph(row + Vector2(column * 8, 0), Palette.status_glyph(effect), 12,
				Palette.effect_color(effect))

func _glyph(spot: Vector2, symbol: String, font_size: int, tint: Color) -> void:
	var face := Palette.DISPLAY if font_size == 27 else FONT
	var baseline := (face.get_ascent(font_size) - face.get_descent(font_size)) * 0.5
	var width := face.get_string_size(symbol, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	draw_string(face, spot + Vector2(-width * 0.5, baseline), symbol,
		HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, tint)

func _draw_ring(spot: Vector2, radius: float, tint: Color) -> void:
	draw_arc(spot, radius, 0, TAU, 144, Color(tint, 0.46), 1.2, true)
	var count := maxi(8, roundi(TAU * radius / 12.0))
	for index: int in count:
		var point := spot + Vector2.from_angle(float(index) * TAU / count) * radius
		if Rect2(Vector2.ZERO, _board_size).has_point(point):
			draw_circle(point, 1.0, tint)

func _health(enemy: CombatRuntime.Enemy, spot: Vector2, tint: Color) -> void:
	var hit := feedback.hits.get(enemy) as Feedback.Hit
	var health := clampf(enemy.hp / enemy.max_hp, 0.0, 1.0)
	var bar := spot + Vector2(-9, -14)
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
			origin.y -= 14 + t * 12
		Ink.reaction(self, origin, 23, event.id, t)
