extends TextureRect

# One texel per cell. The four channels are the east, south, west and north
# connections, so a shared trunk prints just once, regardless of route order.
var _level: LevelDefinition

func _init() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	show_behind_parent = true
	texture_filter = TEXTURE_FILTER_NEAREST
	material = ShaderMaterial.new()
	(material as ShaderMaterial).shader = preload("res://src/presentation/lanes.gdshader")

func set_level(level: LevelDefinition) -> void:
	if _level == level:
		return
	_level = level
	var links := Image.create(level.size.x, level.size.y, false, Image.FORMAT_RGBA8)
	for lane in level.route_count:
		var path := level.route_at(lane)
		for i in range(1, path.size()):
			var a := Vector2i(path[i - 1])
			var b := Vector2i(path[i])
			var side := [Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT, Vector2i.UP].find(b - a)
			var start := links.get_pixelv(a)
			var end := links.get_pixelv(b)
			start[side] = 1.0
			end[(side + 2) % 4] = 1.0
			links.set_pixelv(a, start)
			links.set_pixelv(b, end)
	texture = ImageTexture.create_from_image(links)

# A quarter circle joins adjacent edge midpoints with matching tangents.
# Only the rendered pose changes. The simulation still advances in cells.
static func pose(path: PackedVector2Array, progress: float) -> Transform2D:
	var i := clampi(roundi(progress), 0, path.size() - 1)
	var t := progress - i
	var before := path[i] - path[i - 1] if i > 0 else path[1] - path[0]
	var after := path[i + 1] - path[i] if i + 1 < path.size() else before
	if before.dot(after) == 0.0:
		var pivot := path[i] + (after - before) * 0.5
		var rotation_angle := before.angle_to(after) * (t + 0.5)
		return Transform2D(before.angle() + rotation_angle, pivot - after.rotated(rotation_angle) * 0.5)
	var direction := before if t < 0.0 else after
	return Transform2D(direction.angle(), path[i] + direction * t)
