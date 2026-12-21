extends TextureRect

const SHADER := preload("res://src/word_press.gdshader")
var _words: Array[Dictionary] = []

func _init() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	show_behind_parent = true
	texture_filter = TEXTURE_FILTER_NEAREST
	material = ShaderMaterial.new()
	(material as ShaderMaterial).shader = SHADER
	hide()

func set_words(words: Array[Dictionary], dimensions: Vector2i) -> void:
	if is_same(words, _words):
		return
	_words = words
	visible = not words.is_empty()
	if not visible:
		return
	# Each pair stores the distance to both ends, including this cell.
	var spans := Image.create(dimensions.x, dimensions.y, false, Image.FORMAT_RGBA8)
	for word in words:
		var members: Array[Vector2i] = word["members"]
		var channel := 0 if word["axis"] == Vector2i.RIGHT else 2
		for i in members.size():
			var cell := members[i]
			var span := spans.get_pixelv(cell)
			span[channel] = (i + 1) / 255.0
			span[channel + 1] = (members.size() - i) / 255.0
			spans.set_pixelv(cell, span)
	texture = ImageTexture.create_from_image(spans)
