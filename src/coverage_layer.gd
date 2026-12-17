extends RefCounted

# One mask per color. Write opaque spans, then tint the whole union once.
# Rebuild only when the board or the sources change, never for hover or animation.
var _preview := Vector3.ZERO
var _size: Vector2i
var _circles: Array
var texture: ImageTexture

func update(size: Vector2i, circles: Array, preview := Vector3.ZERO) -> void:
	if preview == _preview and size == _size and circles == _circles:
		return
	_preview = preview
	_size = size
	_circles = circles.duplicate()
	var fill := circles
	if preview.z > 0 and not circles.has(preview):
		fill = circles + [preview]
	texture = ImageTexture.create_from_image(_wash(size, fill))

# Paint every footprint at a given opacity before moving inward. Overlap takes
# the strongest wash, independent of source order. Road caps use the solid mask.
static func _wash(size: Vector2i, circles: Array) -> Image:
	var mask := Image.create(size.x, size.y, false, Image.FORMAT_RGBA8)
	mask.fill(Color(1, 1, 1, 0))
	for band in 6:
		var opacity := Color(Color.WHITE, (band + 1) / 6.0)
		for circle: Vector3 in circles:
			var radius := circle.z * (1.0 - band * 0.061)
			var seed_angle := circle.x * 0.13 + circle.y * 0.21 + band * 0.7
			var top := maxi(0, floori(circle.y - radius))
			var bottom := mini(size.y, ceili(circle.y + radius))
			for y in range(top, bottom):
				var dy := y + 0.5 - circle.y
				var span := sqrt(maxf(0, radius * radius - dy * dy))
				var a := seed_angle + dy * 0.16
				var ragged := 0.035 * sin(a) + 0.018 * sin(a * 3.7) + 0.008 * sin(13 * a)
				var left := maxi(0, roundi(circle.x - span * (0.935 + ragged)))
				var right := mini(size.x, roundi(circle.x + span * (0.935 - ragged)))
				if right > left:
					mask.fill_rect(Rect2i(left, y, right - left, 1), opacity)
	return mask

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
