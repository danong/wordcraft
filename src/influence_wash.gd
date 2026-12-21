extends TextureRect

# Mix pigment once per layout. The shader adds paper-scale detail at screen resolution.
const SHADER := preload("res://src/influence_wash.gdshader")
const PIGMENTS := {
	"fire": Color("ef4a24"), "water": Color("019bd1"), "ice": Color("58c3eb"),
	"wind": Color("17b8a5"), "earth": Color("b97539"), "nature": Color("49b93e"),
	"lightning": Color("ffac00"),
}
const RESOLUTION := 12
const MARGIN := 4
var _sources: Dictionary[Vector2i, ElementalInfluence] = {}
var _dimensions := Vector2i.ZERO
var _paint := ShaderMaterial.new()
var _progress := 1.0

func _init() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	show_behind_parent = true
	expand_mode = EXPAND_IGNORE_SIZE
	texture_filter = TEXTURE_FILTER_LINEAR
	_paint.shader = SHADER
	material = _paint
	hide()

func frame(bounds: Rect2, pitch: float) -> void:
	var padded := bounds.grow(MARGIN * pitch)
	position = padded.position
	size = padded.size

func spread(progress: float) -> void:
	if progress == _progress:
		return
	_progress = progress
	_paint.set_shader_parameter("spread", progress)
	if progress >= 1.0:
		_paint.set_shader_parameter("previous", null)

func update(towers: Array[TowerInstance], dimensions: Vector2i, progress: float) -> void:
	var sources: Dictionary[Vector2i, ElementalInfluence] = {}
	for tower in towers:
		var ink := tower.configuration.influence
		if ink and ink.affinity > 0:
			sources[tower.cell] = ink
	spread(progress)
	if _dimensions == dimensions and _sources == sources:
		return
	if progress < 1.0:
		_paint.set_shader_parameter("previous", texture)
	_sources = sources
	_dimensions = dimensions
	visible = not sources.is_empty()
	if not visible:
		texture = null
		return
	var extent := (dimensions + Vector2i.ONE * MARGIN * 2) * RESOLUTION
	var mixture := PackedColorArray()
	mixture.resize(extent.x * extent.y)
	mixture.fill(Color(0, 0, 0, 0))
	for cell in sources:
		_deposit(mixture, extent.x, cell, sources[cell])
	var mix_map := Image.create(extent.x, extent.y, false, Image.FORMAT_RGBA8)
	for i in mixture.size():
		var pigment := mixture[i]
		if pigment.a > 0:
			var density := 1.0 - exp(-pigment.a)
			mix_map.set_pixel(i % extent.x, floori(i / float(extent.x)),
				Color(pigment / pigment.a, density))
	mix_map.fix_alpha_edges()
	texture = ImageTexture.create_from_image(mix_map)

static func _deposit(mixture: PackedColorArray, width: int,
		cell: Vector2i, ink: ElementalInfluence) -> void:
	var center := (Vector2(cell) + Vector2.ONE * (MARGIN + 0.5)) * RESOLUTION
	var reach := ink.radius if ink.radius > 0 else 0.25 + ink.affinity * 0.065
	var radius := reach * RESOLUTION
	var tint: Color = PIGMENTS[ink.element]
	var amount := 0.12 + 0.105 * ink.affinity
	for y in range(floori(center.y - radius), ceili(center.y + radius)):
		for x in range(floori(center.x - radius), ceili(center.x + radius)):
			var d := Vector2(x + 0.5, y + 0.5).distance_to(center) / radius
			if d >= 1.0:
				continue
			# Favor the nearest source so mixed washes retain their distinct centers.
			var weight: float = 0.48 + 7.0 * pow(1.0 - d, 5) if ink.radius > 0 else 1.1
			mixture[x + y * width] += tint * amount * weight * (1.0 - smoothstep(0.94, 1.0, d))
