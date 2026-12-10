extends RefCounted

const Level := preload("res://src/level_definition.gd")

const Routes := preload("res://src/generated_routes.gd")

class MapStats:
	var word: String
	var score: int
	var topology: String
	var level: Level
	var lengths: Array[int] = []
	var road := 0
	var blocked := 0
	var enhanced := 0
	var attempts: int
	var fallback: bool
	var adjacent := 0
	var longest := 0
	var between := 0

	func road_share() -> float:
		return float(road) / (level.size.x * level.size.y)

	func blocked_share() -> float:
		return float(blocked) / (level.size.x * level.size.y - road)

static func measure(level: Level, score: int, attempts: int, fallback: bool) -> MapStats:
	var map := MapStats.new()
	map.word = level.seed_word
	map.level = level
	map.score = score
	map.attempts = attempts
	map.fallback = fallback
	var routes: Array[Array] = []
	var road: Dictionary[Vector2i, bool] = {}
	var entries := {}
	var exits := {}
	for index: int in level.route_count:
		var route := level.route_at(index)
		entries[route[0]] = true
		exits[route[-1]] = true
		map.lengths.append(route.size() - 1)
		var cells: Array[Vector2i] = []
		for point: Vector2 in route:
			cells.append(Vector2i(point))
			road[Vector2i(point)] = true
		routes.append(cells)
	var spacing := Routes.spacing(routes, road)
	map.adjacent = spacing.adjacent
	map.longest = spacing.longest
	for cell: Vector2i in spacing.between:
		map.between += int(level.is_buildable(cell))
	map.topology = "independent"
	if entries.size() < level.route_count:
		map.topology = "branching"
	elif exits.size() < level.route_count:
		map.topology = "converging"
	for y: int in level.size.y:
		for x: int in level.size.x:
			var tile := level.terrain_at(Vector2i(x, y))
			map.road += int(tile == Level.Terrain.ROAD)
			map.blocked += int(tile == Level.Terrain.BLOCKED)
			map.enhanced += int(tile in Level.ENHANCEMENTS)
	return map

static func report(maps: Array[MapStats]) -> String:
	var counts := {}
	var lengths: Array[int] = []
	var road: Array[float] = []
	var blocked: Array[float] = []
	var enhanced: Array[int] = []
	var adjacent: Array[int] = []
	var longest: Array[int] = []
	var between: Array[int] = []
	var retries := 0
	var extra_attempts := 0
	var fallbacks := 0
	for map: MapStats in maps:
		counts[map.topology] = int(counts.get(map.topology, 0)) + 1
		lengths.append_array(map.lengths)
		road.append(map.road_share() * 100.0)
		blocked.append(map.blocked_share() * 100.0)
		enhanced.append(map.enhanced)
		adjacent.append(map.adjacent)
		longest.append(map.longest)
		between.append(map.between)
		retries += int(map.attempts > 1)
		extra_attempts += map.attempts - 1
		fallbacks += int(map.fallback)
	return ("Maps %d | topology %s\n"
		+ "Min / mean / max: route transitions %s | road %% %s | blocked %% %s | enhanced tiles %s\n"
		+ "Adjacent edge pairs %s | longest adjacent stretch %s | buildable cells between roads %s\n"
		+ "Retried %d (%.1f%%), %d extra attempts | fallback %d (%.1f%%)") % [
		maps.size(), JSON.stringify(counts), _range(lengths), _range(road), _range(blocked),
		_range(enhanced), _range(adjacent), _range(longest), _range(between), retries, 100.0 * retries / maps.size(), extra_attempts,
		fallbacks, 100.0 * fallbacks / maps.size(),
	]

static func _range(values: Array) -> String:
	var total := 0.0
	for value: float in values:
		total += value
	return "%.1f / %.1f / %.1f" % [values.min(), total / values.size(), values.max()]

# One map per size and topology. Alternate score extremes within each group.
static func save_contact_sheet(maps: Array[MapStats], path: String) -> Error:
	const WIDTH := 996
	const HEIGHT := 1048
	var svg := ['<svg xmlns="http://www.w3.org/2000/svg" width="%d" height="%d">' % [WIDTH, HEIGHT],
		'<rect width="100%" height="100%" fill="#10171b"/>']
	var captions: Array[String] = []
	var topologies := ["independent", "converging", "branching"]
	for row: int in 4:
		for column: int in topologies.size():
			var high := (row + column) % 2 == 1
			var selected: MapStats
			for map: MapStats in maps:
				if map.topology != topologies[column] or ((map.word.length() - 3) >> 1) != row:
					continue
				if selected == null or (map.score > selected.score if high else map.score < selected.score):
					selected = map
			if selected == null:
				return ERR_DOES_NOT_EXIST
			var origin := Vector2i(16 + column * 332, 18 + row * 250)
			captions.append("%s  %d pts  %s" % [selected.word, selected.score, selected.topology])
			_map_svg(svg, selected.level, origin + Vector2i(0, 24))
	svg.append("</svg>")
	var sheet := Image.new()
	var error := sheet.load_svg_from_string("\n".join(svg))
	if error != OK:
		return error
	# Godot's SVG rasterizer omits text. Draw captions from the bundled font bitmap.
	_draw_captions(sheet, captions)
	return sheet.save_png(path)

static func _map_svg(svg: Array, level: Level, origin: Vector2i) -> void:
	const CELL := 15
	for y: int in level.size.y:
		for x: int in level.size.x:
			var color := "#223139"
			var tile := level.terrain_at(Vector2i(x, y))
			if tile == Level.Terrain.BLOCKED:
				color = "#815767"
			elif tile in Level.ENHANCEMENTS:
				color = "#bca568"
			elif tile == Level.Terrain.ROAD:
				color = "#284952"
			svg.append('<rect x="%d" y="%d" width="14" height="14" fill="%s"/>' % [
				origin.x + x * CELL, origin.y + y * CELL, color])
	var entries := {}
	var exits := {}
	var incoming := {}
	var outgoing := {}
	var edges := {}
	for index: int in level.route_count:
		var route := level.route_at(index)
		entries[route[0]] = true
		exits[route[-1]] = true
		var points := PackedStringArray()
		for cell: Vector2 in route:
			var point := Vector2(origin) + cell * CELL + Vector2(7, 7)
			points.append("%d,%d" % [point.x, point.y])
		svg.append('<polyline points="%s" fill="none" stroke="#6ca5b0" stroke-width="2"/>' % " ".join(points))
		for step: int in range(1, route.size()):
			var from := route[step - 1]
			var to := route[step]
			var edge := Vector4(from.x, from.y, to.x, to.y)
			if edges.has(edge):
				continue
			edges[edge] = true
			incoming[to] = int(incoming.get(to, 0)) + 1
			outgoing[from] = int(outgoing.get(from, 0)) + 1
	for cell: Vector2 in incoming:
		if incoming[cell] > 1 or outgoing.get(cell, 0) > 1:
			_dot(svg, origin, cell, "#f3ecde", 4)
	for cell: Vector2 in entries:
		_dot(svg, origin, cell, "#72e0b1", 4)
	for cell: Vector2 in exits:
		_dot(svg, origin, cell, "#f1dea4", 5)

static func _dot(svg: Array, origin: Vector2i, cell: Vector2, color: String, radius: int) -> void:
	svg.append('<circle cx="%d" cy="%d" r="%d" fill="%s"/>' % [
		origin.x + cell.x * 15 + 7, origin.y + cell.y * 15 + 7, radius, color])

static func _draw_captions(sheet: Image, captions: Array[String]) -> void:
	const FONT := preload("res://assets/DejaVuSansMono.ttf")
	const SIZE := 15
	var server := TextServerManager.get_primary_interface()
	var font := FONT.get_rids()[0]
	for index: int in captions.size():
		var origin := Vector2i(16 + index % 3 * 332, 34 + floori(index / 3.0) * 250)
		for character: String in captions[index]:
			var glyph := server.font_get_glyph_index(font, SIZE, character.unicode_at(0), 0)
			var cache_size := Vector2i(SIZE, 0)
			server.font_render_glyph(font, cache_size, glyph)
			var atlas_index := server.font_get_glyph_texture_idx(font, cache_size, glyph)
			if atlas_index >= 0:
				var atlas := server.font_get_texture_image(font, cache_size, atlas_index)
				var rect := Rect2i(server.font_get_glyph_uv_rect(font, cache_size, glyph))
				var offset := Vector2i(server.font_get_glyph_offset(font, cache_size, glyph))
				for y: int in rect.size.y:
					for x: int in rect.size.x:
						var pixel := Vector2i(x, y)
						var alpha := atlas.get_pixelv(rect.position + pixel).a
						if alpha > 0.0:
							var point := origin + offset + pixel
							sheet.set_pixelv(point, sheet.get_pixelv(point).lerp(Color("#e1e8ea"), alpha))
			origin.x += roundi(server.font_get_glyph_advance(font, SIZE, glyph).x)
