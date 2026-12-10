extends RefCounted

const DIRECTIONS: Array[Vector2i] = [Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT, Vector2i.UP]
const MAX_ROAD_SHARE := 0.50
const NEARBY_BUILD_SITES := 6
const MAX_ADJACENT_STRETCH := 2

class Spacing:
	var adjacent := 0
	var longest := 0
	var between: Dictionary[Vector2i, bool] = {}

class Network:
	var routes: Array[Array] = []
	var road: Dictionary[Vector2i, bool] = {}
	var reserved: Dictionary[Vector2i, bool] = {}

# Construct in landscape coordinates. Lanes keep independent arms separated.
static func construct(size: Vector2i, rng: RandomNumberGenerator) -> Array[Array]:
	var topology := rng.randi_range(0, 2)
	var max_lanes := 2 if topology == 2 or size.y < 10 else 3
	var lanes := rng.randi_range(1 if topology == 0 else 2, max_lanes)
	var lane_rows := size.y - 2 - (lanes - 1)
	var rows: Array[Vector2i] = []
	for lane: int in lanes:
		var first := 1 + lane + floori(float(lane * lane_rows) / lanes)
		var last := lane + floori(float((lane + 1) * lane_rows) / lanes)
		var start := rng.randi_range(first, last)
		var choices: Array[int] = []
		for row: int in range(first, last + 1):
			if row != start and absi(row - start) <= 4:
				choices.append(row)
		rows.append(Vector2i(start, choices[rng.randi_range(0, choices.size() - 1)]))
	var routes: Array[Array] = []
	if topology == 0:
		for band: Vector2i in rows:
			routes.append(_through_lane(size.x - 1, band, rng))
	else:
		var spine_index := 1 if lanes == 3 else rng.randi_range(0, 1)
		var spine := _through_lane(size.x - 1, rows[spine_index], rng)
		routes.append(spine)
		# Join on a straight spine cell, with enough approach to make two lane shifts.
		var joins: Array[int] = []
		for index: int in range(1, spine.size() - 1):
			if spine[index].x >= size.x / 2.0 and spine[index + 1] - spine[index - 1] == Vector2i(2, 0):
				joins.append(index)
		if joins.size() < lanes - 1:
			return []
		for lane: int in lanes:
			if lane == spine_index:
				continue
			var join: int = joins.pop_at(rng.randi_range(0, joins.size() - 1))
			var feeder := _lane(spine[join].x, rows[lane], 2, rng)
			var junction: Vector2i = spine[join]
			_extend(feeder, junction)
			feeder.append_array(spine.slice(join + 1))
			routes.append(feeder)
		if topology == 2:
			for route: Array in routes:
				route.reverse()
	return routes

static func transform(routes: Array[Array], size: Vector2i, flip_x: bool, flip_y: bool,
		transpose: bool) -> void:
	for route: Array in routes:
		for index: int in route.size():
			var cell: Vector2i = route[index]
			if flip_x:
				cell.x = size.x - 1 - cell.x
			if flip_y:
				cell.y = size.y - 1 - cell.y
			route[index] = Vector2i(cell.y, cell.x) if transpose else cell

static func _through_lane(end_x: int, rows: Vector2i, rng: RandomNumberGenerator) -> Array[Vector2i]:
	var gap := absi(rows.x - rows.y)
	# A complete route needs at least three vertical steps. Wider lanes need fewer turns.
	var min_shifts := ceili(3.0 / gap)
	var max_shifts := mini(end_x >> 1, mini(4, floori(9.0 / gap)))
	return _lane(end_x, rows, rng.randi_range(maxi(2, min_shifts), max_shifts), rng)

static func _lane(end_x: int, rows: Vector2i, shifts: int, rng: RandomNumberGenerator) -> Array[Vector2i]:
	var columns: Array[int] = []
	for x: int in range(1, end_x - shifts + 1):
		columns.append(x)
	var turns: Array[int] = []
	for index: int in shifts:
		turns.append(columns.pop_at(rng.randi_range(0, columns.size() - 1)))
	turns.sort()
	var route: Array[Vector2i] = [Vector2i(0, rows.x)]
	var row := rows.x
	for index: int in turns.size():
		var x := turns[index] + index
		_extend(route, Vector2i(x, row))
		row = rows.y if row == rows.x else rows.x
		_extend(route, Vector2i(x, row))
	_extend(route, Vector2i(end_x, row))
	return route

static func _extend(route: Array[Vector2i], destination: Vector2i) -> void:
	var cell := route[-1]
	var step := (destination - cell).sign()
	while cell != destination:
		cell += step
		route.append(cell)

static func fallback(size: Vector2i) -> Array[Array]:
	var route: Array[Vector2i] = [Vector2i(0, 2)]
	for corner: Vector2i in [
		Vector2i(2, 2), Vector2i(2, 4), Vector2i(size.x - 3, 4),
		Vector2i(size.x - 3, 2), Vector2i(size.x - 1, 2),
	]:
		_extend(route, corner)
	return [route]

static func validate(size: Vector2i, routes: Array[Array]) -> Network:
	var network := Network.new()
	var bounds := Rect2i(Vector2i.ZERO, size)
	var entries: Dictionary[Vector2i, bool] = {}
	var exits: Dictionary[Vector2i, bool] = {}
	var incoming: Dictionary[Vector2i, Array] = {}
	var outgoing: Dictionary[Vector2i, Array] = {}
	for route: Array in routes:
		if route.size() - 1 < maxi(size.x, size.y) + 2 or route.size() - 1 > size.x + size.y + 4:
			return null
		var entry: Vector2i = route[0]
		var exit: Vector2i = route[-1]
		if not _perimeter(entry, size) or not _perimeter(exit, size):
			return null
		entries[entry] = true
		exits[exit] = true
	if entries.is_empty() or entries.size() > 3:
		return null
	for route: Array in routes:
		var seen: Dictionary[Vector2i, bool] = {}
		var bends := 0
		var heading := Vector2i.ZERO
		for index: int in route.size():
			var cell: Vector2i = route[index]
			if not bounds.has_point(cell) or seen.has(cell):
				return null
			if (entries.has(cell) and index != 0) or (exits.has(cell) and index != route.size() - 1):
				return null
			seen[cell] = true
			network.road[cell] = true
			if index > 0:
				var previous: Vector2i = route[index - 1]
				var step := cell - previous
				if step not in DIRECTIONS:
					return null
				if index > 1 and step != heading:
					bends += 1
				heading = step
				_add_edge(outgoing, previous, cell)
				_add_edge(incoming, cell, previous)
		if bends > 8:
			return null
	if float(network.road.size()) / bounds.get_area() > MAX_ROAD_SHARE:
		return null
	var branches := 0
	for cell: Vector2i in network.road:
		var inputs: int = incoming.get(cell, []).size()
		var outputs: int = outgoing.get(cell, []).size()
		if inputs > 1 and outputs > 1:
			return null
		branches += int(outputs > 1)
	if branches > 1 or not _acyclic(entries, incoming, outgoing, network.road.size()):
		return null
	for index: int in routes.size():
		for other: int in index:
			if not _shared_segment(routes[index], routes[other]):
				return null
	var separation := spacing(routes, network.road)
	if separation.longest > MAX_ADJACENT_STRETCH:
		return null
	network.reserved.merge(separation.between)
	# Reserve one corridor per axis and nearby sites for every complete route.
	for direction: Vector2i in [Vector2i.RIGHT, Vector2i.DOWN]:
		var corridor := _corridor(bounds, network.road, direction)
		if corridor.is_empty():
			return null
		for cell: Vector2i in corridor:
			network.reserved[cell] = true
	for route: Array in routes:
		var sites: Dictionary[Vector2i, bool] = {}
		for index: int in range(1, route.size(), 2):
			for direction: Vector2i in DIRECTIONS:
				var cell: Vector2i = route[index] + direction
				if bounds.has_point(cell) and not network.road.has(cell):
					sites[cell] = true
			if sites.size() >= NEARBY_BUILD_SITES:
				break
		if sites.size() < NEARBY_BUILD_SITES:
			return null
		network.reserved.merge(sites)
	var non_road := bounds.get_area() - network.road.size()
	if non_road - network.reserved.size() < ceili(non_road * 0.20):
		return null
	network.routes = routes
	return network

# Index unique undirected edges by their starting cell on each axis.
static func spacing(routes: Array[Array], road: Dictionary[Vector2i, bool]) -> Spacing:
	var result := Spacing.new()
	for axis: Vector2i in [Vector2i.RIGHT, Vector2i.DOWN]:
		var cross := Vector2i(axis.y, axis.x)
		var edges: Dictionary[Vector2i, bool] = {}
		for route: Array in routes:
			for index: int in range(1, route.size()):
				var start: Vector2i = route[index - 1]
				var end: Vector2i = route[index]
				if end - start == axis:
					edges[start] = true
				elif start - end == axis:
					edges[end] = true
		for start: Vector2i in edges:
			if edges.has(start + cross):
				result.adjacent += 1
				if not (edges.has(start - axis) and edges.has(start - axis + cross)):
					var length := 1
					while edges.has(start + length * axis) and edges.has(start + length * axis + cross):
						length += 1
					result.longest = maxi(result.longest, length)
			if edges.has(start + 2 * cross):
				for cell: Vector2i in [start + cross, start + cross + axis]:
					if not road.has(cell):
						result.between[cell] = true
	return result

static func _perimeter(cell: Vector2i, size: Vector2i) -> bool:
	return cell.x == 0 or cell.y == 0 or cell.x == size.x - 1 or cell.y == size.y - 1

static func _add_edge(edges: Dictionary[Vector2i, Array], source: Vector2i, target: Vector2i) -> void:
	if not edges.has(source):
		edges[source] = []
	if target not in edges[source]:
		edges[source].append(target)

static func _acyclic(entries: Dictionary[Vector2i, bool], incoming: Dictionary[Vector2i, Array],
		outgoing: Dictionary[Vector2i, Array], road_count: int) -> bool:
	var ready := entries.keys()
	var processed := 0
	var degrees := {}
	while not ready.is_empty():
		var cell: Vector2i = ready.pop_back()
		processed += 1
		for next: Vector2i in outgoing.get(cell, []):
			var remaining := int(degrees.get(next, incoming[next].size())) - 1
			degrees[next] = remaining
			if remaining == 0:
				ready.append(next)
	return processed == road_count

static func _shared_segment(first: Array, second: Array) -> bool:
	var previous := -1
	var distance := -1
	var shared := 0
	for index: int in first.size():
		var match_index := second.find(first[index])
		if match_index == -1:
			continue
		if previous != -1 and (index != previous + 1 or match_index != index + distance):
			return false
		previous = index
		distance = match_index - index
		shared += 1
	# Independent routes share nothing. Connected routes share a prefix or suffix edge.
	return shared == 0 or (shared >= 2 and shared < maxi(first.size(), second.size())
		and (first[0] == second[0] or first[-1] == second[-1]))

static func _corridor(bounds: Rect2i, road: Dictionary[Vector2i, bool],
		direction: Vector2i) -> Array[Vector2i]:
	for y: int in bounds.size.y:
		for x: int in bounds.size.x:
			var start := Vector2i(x, y)
			if not bounds.has_point(start + 3 * direction):
				continue
			var cells: Array[Vector2i] = []
			for offset: int in 4:
				var cell := start + offset * direction
				if road.has(cell):
					break
				cells.append(cell)
			if cells.size() == 4:
				return cells
	return []
