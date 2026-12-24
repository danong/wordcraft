extends RefCounted

const Routes := preload("res://src/generated_routes.gd")
const Level := preload("res://src/level_definition.gd")

# Keep the production distribution and RNG draw range stable.
const ENHANCEMENT_DRAW: Array[Level.Terrain] = [
	Level.Terrain.DMG, Level.Terrain.DMG, Level.Terrain.DMG,
	Level.Terrain.RNG, Level.Terrain.SPD, Level.Terrain.DMG,
]

static func blocked_count(non_road: int, score: int) -> int:
	return roundi(non_road * lerpf(0.05, 0.15, clampf((score - 3) / 32.0, 0.0, 1.0)))

static func create(size: Vector2i, network: Routes.Network, score: int,
		rng: RandomNumberGenerator) -> Dictionary[Vector2i, Level.Terrain]:
	var available: Array[Vector2i] = []
	var nearby: Array[Vector2i] = []
	var bounds := Rect2i(Vector2i.ZERO, size)
	for y: int in size.y:
		for x: int in size.x:
			var cell := Vector2i(x, y)
			if network.road.has(cell):
				continue
			if not network.reserved.has(cell):
				available.append(cell)
			if _near_road(cell, network.road):
				nearby.append(cell)

	var non_road := bounds.get_area() - network.road.size()
	var tiles: Dictionary[Vector2i, Level.Terrain] = {}
	for index: int in roundi(non_road * 0.05):
		var cell: Vector2i = nearby.pop_at(rng.randi_range(0, nearby.size() - 1))
		tiles[cell] = ENHANCEMENT_DRAW[rng.randi_range(0, ENHANCEMENT_DRAW.size() - 1)]
		available.erase(cell)

	var remaining := blocked_count(non_road, score)
	while remaining > 0 and not available.is_empty():
		var cell := _block_site(available, size, network.road, rng)
		available.erase(cell)
		var cluster: Array[Vector2i] = [cell]
		var target := mini(remaining, rng.randi_range(2, 4))
		while cluster.size() < target:
			var frontier: Array[Vector2i] = []
			for member: Vector2i in cluster:
				for direction: Vector2i in Routes.DIRECTIONS:
					var next := member + direction
					if next in available and next not in frontier:
						frontier.append(next)
			if frontier.is_empty():
				break
			var next := _block_site(frontier, size, network.road, rng)
			available.erase(next)
			cluster.append(next)
		for member: Vector2i in cluster:
			tiles[member] = Level.Terrain.BLOCKED
		remaining -= cluster.size()
	assert(remaining == 0, "Validated routes must leave room for terrain.")
	return tiles

static func _near_road(cell: Vector2i, road: Dictionary[Vector2i, bool]) -> bool:
	for step: Vector2i in Routes.DIRECTIONS:
		if road.has(cell + step):
			return true
		for other: Vector2i in Routes.DIRECTIONS:
			if road.has(cell + step + other):
				return true
	return false

# Prefer the perimeter and cells away from roads for blocked clusters.
static func _block_site(candidates: Array[Vector2i], size: Vector2i, road: Dictionary[Vector2i, bool],
		rng: RandomNumberGenerator) -> Vector2i:
	var preferred: Array[Vector2i] = []
	for cell: Vector2i in candidates:
		if cell.x == 0 or cell.y == 0 or cell.x == size.x - 1 or cell.y == size.y - 1:
			preferred.append(cell)
		elif not _near_road(cell, road):
			preferred.append(cell)
	var pool := candidates if preferred.is_empty() else preferred
	return pool[rng.randi_range(0, pool.size() - 1)]
