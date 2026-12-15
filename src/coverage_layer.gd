extends RefCounted

# One mask per color. Write opaque spans, then tint the whole union once.
# Rebuild only when the board or the sources change, never for hover or animation.
var _dashed := false
var _preview := Vector3.ZERO
var _size: Vector2i
var _circles: Array
var texture: ImageTexture
var edges: Array[PackedVector2Array] = []

func update(size: Vector2i, circles: Array, dashed: bool, preview := Vector3.ZERO) -> void:
	if preview == _preview and size == _size and circles == _circles and dashed == _dashed:
		return
	_preview = preview
	_size = size
	_dashed = dashed
	_circles = circles.duplicate()
	var fill := circles
	if preview.z > 0 and not circles.has(preview):
		fill = circles + [preview]
	texture = ImageTexture.create_from_image(_mask(size, fill))
	edges.clear()
	for circle: Vector3 in circles:
		_outline(circle, dashed)

static func _mask(size: Vector2i, circles: Array) -> Image:
	var mask := Image.create(size.x, size.y, false, Image.FORMAT_RGBA8)
	mask.fill(Color(1, 1, 1, 0))
	for circle: Vector3 in circles:
		var center := Vector2(circle.x, circle.y)
		var radius := circle.z
		for y in range(maxi(0, floori(center.y - radius)), mini(size.y, ceili(center.y + radius))):
			var dy := y + 0.5 - center.y
			var half_width := sqrt(maxf(0, radius * radius - dy * dy))
			var left := maxi(0, roundi(center.x - half_width))
			var right := mini(size.x, roundi(center.x + half_width))
			mask.fill_rect(Rect2i(left, y, right - left, 1), Color.WHITE)
	return mask

func _outline(circle: Vector3, dashed: bool) -> void:
	var center := Vector2(circle.x, circle.y)
	var radius := circle.z
	var neighbors: Array[Vector3] = []
	for other: Vector3 in _circles:
		if other != circle and center.distance_to(Vector2(other.x, other.y)) < radius + other.z:
			neighbors.append(other)
	# Test short segments at their midpoints so even holes between towers keep an edge.
	var steps := maxi(12, roundi(TAU * radius / 14)) * 8
	var line := PackedVector2Array()
	var angle := TAU / steps
	for i in steps:
		var midpoint := center + radius * Vector2.from_angle((i + 0.5) * angle)
		var visible := not dashed or i % 8 < 5
		for other in neighbors:
			if midpoint.distance_squared_to(Vector2(other.x, other.y)) < other.z * other.z:
				visible = false
				break
		if visible:
			if line.is_empty():
				line.append(center + radius * Vector2.from_angle(i * angle))
			line.append(center + radius * Vector2.from_angle((i + 1) * angle))
		elif not line.is_empty():
			edges.append(line)
			line = PackedVector2Array()
	if not line.is_empty():
		edges.append(line)
