# Run with godot --script scripts/bake_initials.gd using a graphical renderer.
extends SceneTree

const FACE := preload("res://assets/DejaVuSerifCondensed-Bold.ttf")
const SIZE := 224
const PLATE := Vector2i(SIZE * 8, SIZE * 4)

func _initialize() -> void:
	_bake.call_deferred()

func _bake() -> void:
	var viewport := SubViewport.new()
	viewport.size = PLATE
	viewport.transparent_bg = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	var type := Node2D.new()
	viewport.add_child(type)
	type.draw.connect(_letters.bind(type))
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var mask := viewport.get_texture().get_image()
	var narrow := _blur(mask, 2)
	var soft := _blur(mask, 4)
	var wide := _blur(mask, 9)
	var atlas := Image.create(PLATE.x, PLATE.y * 2, false, Image.FORMAT_RGBA8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 13
	for y in range(7, PLATE.y - 7):
		for x in range(5, PLATE.x - 5):
			var a := mask.get_pixel(x, y).a
			var w := wide.get_pixel(x, y).a
			if w + a + soft.get_pixel(x, y).a < 0.005:
				continue
			var edge := (narrow.get_pixel(x+1, y+2).a - narrow.get_pixel(x-1, y-2).a) * 0.28
			edge += (soft.get_pixel(x+2, y+2).a - soft.get_pixel(x-2, y-2).a) * 0.72
			var slope := wide.get_pixel(x+5, y+7).a - wide.get_pixel(x-5, y-7).a
			var light := -(edge * 0.72 + slope * 0.18)
			var grain := rng.randfn(0, 0.022)
			var shadow := clampf(-light * 0.75 + 0.15 * absf(w-a) + grain, 0, 0.81)
			var shine := clampf(light * 1.05 + grain, 0, 0.99)
			atlas.set_pixel(x, y, Color(Color.WHITE, a * 0.94))
			var relief := Color(0.13, 0.095, 0.075, shadow)
			atlas.set_pixel(x, y + PLATE.y, relief.blend(Color(1, 0.995, 0.965, shine * (1 - 0.63*a))))
	quit(atlas.save_png("res://assets/initials.png"))

func _letters(type: Node2D) -> void:
	for i in 26:
		var letter := String.chr(65 + i)
		var width := FACE.get_string_size(letter, HORIZONTAL_ALIGNMENT_LEFT, -1, 174).x
		var origin := Vector2(i % 8, floori(i / 8.0)) * SIZE
		type.draw_string(FACE, origin + Vector2(112 - width / 2, 175), letter, HORIZONTAL_ALIGNMENT_LEFT, -1, 174)

func _blur(mask: Image, divisor: int) -> Image:
	var image := mask.duplicate() as Image
	image.resize(PLATE.x / divisor, PLATE.y / divisor, Image.INTERPOLATE_LANCZOS)
	image.resize(PLATE.x, PLATE.y, Image.INTERPOLATE_CUBIC)
	return image
