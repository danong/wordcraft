extends TextureRect

const SHADER := preload("res://src/scorched_paper.gdshader")
var _level: LevelDefinition

func _init() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	show_behind_parent = true
	texture_filter = TEXTURE_FILTER_NEAREST
	material = ShaderMaterial.new()
	(material as ShaderMaterial).shader = SHADER

func set_level(level: LevelDefinition) -> void:
	if level == _level:
		return
	_level = level
	# An empty cell around the map lets the singe feather into the margins.
	var image := Image.create(level.size.x + 2, level.size.y + 2, false, Image.FORMAT_RGBA8)
	visible = false
	for y in level.size.y:
		for x in level.size.x:
			if level.terrain_at(Vector2i(x, y)) == LevelDefinition.Terrain.BLOCKED:
				image.set_pixel(x + 1, y + 1, Color.WHITE)
				visible = true
	texture = ImageTexture.create_from_image(image)
