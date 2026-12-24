extends Control

const UI := preload("res://src/ui_theme.gd")
const ART := preload("res://assets/placeholder_menu.png")
const BOUNDS := [Rect2(18, 270, 461, 460), Rect2(552, 270, 563, 460), Rect2(1190, 270, 464, 460)]
const IVORY := Color("#f5e6cb")
const BRASS := Color("#c7a26a")
const SHADOW := Color("#16100e")
const TEAL := Color("#244c45")
const PORTRAIT_CUTS := Vector2(250, 720)
const PORTRAIT_BANDS := Vector2(0.33, 0.62)

var rooms: Array[Button] = []
var header := HBoxContainer.new()
var actions := HBoxContainer.new()
var welcome := VBoxContainer.new()

var _wordmark := Control.new()
var _wordmark_size := 48
var _art_rect := Rect2()
var _portrait := false
var _glow := _gradient(Color("#ffe1a847"), Color("#ffe1a800"), true)
var _label_shade := _gradient(Color("#18100dd9"), Color("#18100d00"), true)
var _edge := _gradient(Color("#140e0cdd"), Color("#140e0c00"))
var _floor := _gradient(Color("#140e0c00"), Color("#140e0cdd"))

func setup(open_room: Callable) -> void:
	clip_contents = true
	add_child(header)
	header.add_theme_constant_override("separation", 9)
	_wordmark.mouse_filter = MOUSE_FILTER_IGNORE
	_wordmark.size_flags_horizontal = SIZE_EXPAND_FILL
	_wordmark.draw.connect(_draw_wordmark)
	header.add_child(_wordmark)

	for index in LibraryUpgrades.ROOMS.size():
		var room := Button.new()
		rooms.append(room)
		add_child(room)
		_style_text(room, 36, true)
		room.text = LibraryUpgrades.ROOMS[index]
		room.pressed.connect(open_room.bind(index))
		room.mouse_entered.connect(queue_redraw)
		room.mouse_exited.connect(queue_redraw)
		room.focus_entered.connect(queue_redraw)
		room.focus_exited.connect(queue_redraw)
	add_child(actions)
	actions.alignment = BoxContainer.ALIGNMENT_CENTER
	actions.add_theme_constant_override("separation", 18)
	add_child(welcome)
	welcome.alignment = BoxContainer.ALIGNMENT_CENTER
	welcome.add_theme_constant_override("separation", 4)
	resized.connect(_fit_scene)
	_fit_scene.call_deferred()

func command(parent: Container, caption: String, callback: Callable, primary := false) -> Button:
	var button := UI.button(parent, caption, callback)
	var points := 22 if UI.phone else 20
	_style_text(button, points if primary else points - 4, primary)
	var stock := StyleBoxEmpty.new()
	stock.content_margin_left = 10
	stock.content_margin_right = 10
	for state in ["normal", "hover", "pressed", "disabled"]:
		button.add_theme_stylebox_override(state, stock)
	button.custom_minimum_size.y = 64 if UI.phone else (54 if primary else 40)
	button.add_theme_stylebox_override("focus", _focus_rule())
	if primary:
		button.custom_minimum_size.x = 164
		button.add_theme_stylebox_override("normal", UI.style(Color(TEAL, 0.97), BRASS))
		button.add_theme_stylebox_override("hover", UI.style(TEAL.lightened(0.12), IVORY))
		button.add_theme_stylebox_override("pressed", UI.style(TEAL.darkened(0.16), BRASS))
	return button

func _style_text(button: Button, points: int, heading: bool) -> void:
	button.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	button.add_theme_font_override("font", UI.DISPLAY if heading else UI.BOOK)
	button.add_theme_font_size_override("font_size", points)
	var empty := StyleBoxEmpty.new()
	for state in ["normal", "hover", "pressed", "focus", "disabled"]:
		button.add_theme_stylebox_override(state, empty)
	button.add_theme_color_override("font_color", IVORY)
	button.add_theme_color_override("font_disabled_color", Color(IVORY, 0.5))
	var active_colors := [
		"font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color",
	]
	for state in active_colors:
		button.add_theme_color_override(state, Color("#fff2d5"))
	button.add_theme_color_override("font_outline_color", Color(SHADOW, 0.82))
	button.add_theme_constant_override("outline_size", 5)

func _focus_rule() -> StyleBoxFlat:
	var rule := UI.style(Color.TRANSPARENT, BRASS)
	rule.set_border_width_all(0)
	rule.border_width_bottom = 2
	return rule

func _fit_scene() -> void:
	_portrait = size.x < size.y * 1.3
	var fit := size.x / ART.get_width()
	var cover := maxf(fit, size.y / ART.get_height())
	var scene_size := ART.get_size() * (fit if _portrait else cover)
	_art_rect = Rect2((size - scene_size) * 0.5, scene_size)
	var padding := clampf(size.x * 0.032, 16, 56)
	header.position = Vector2(padding, 12 if _portrait else 17)
	header.size = Vector2(size.x - padding * 2, 64 if UI.phone else 54)
	_wordmark_size = 36 if _portrait else clampi(int(size.y * 0.064), 36, 65)
	_wordmark.queue_redraw()
	var art_scale := _art_rect.size.x / ART.get_width()
	for index in rooms.size():
		var bounds: Rect2 = BOUNDS[index]
		var origin := Vector2(_art_rect.position.x + bounds.position.x * art_scale,
			_scene_y(bounds.position.y))
		var extent := Vector2(bounds.size.x * art_scale, _scene_y(bounds.end.y) - origin.y)
		var target := Rect2(origin, extent).intersection(Rect2(Vector2.ZERO, size))
		var button := rooms[index]
		var title_size := 26 if _portrait else clampi(int(size.y * 0.048), 30, 42)
		button.add_theme_font_size_override("font_size", title_size)
		button.position = target.position
		button.size = target.size

	var action_height := 64.0 if UI.phone else 54.0
	var action_y := clampf(_scene_y(802) - action_height / 2,
		size.y * 0.68, size.y - action_height - 8)
	welcome.position = Vector2(0, action_y + 74 if _portrait else action_y - 109)
	welcome.size = Vector2(size.x, 101)
	actions.position = Vector2(0, action_y)
	actions.size = Vector2(size.x, action_height)
	queue_redraw()

func _scene_y(source_y: float) -> float:
	if not _portrait:
		return _art_rect.position.y + source_y * _art_rect.size.y / ART.get_height()
	# Give the ceiling and floor extra height while the three room bays stay in view.
	if source_y <= PORTRAIT_CUTS.x:
		return remap(source_y, 0, PORTRAIT_CUTS.x, 0, size.y * PORTRAIT_BANDS.x)
	if source_y <= PORTRAIT_CUTS.y:
		return remap(source_y, PORTRAIT_CUTS.x, PORTRAIT_CUTS.y,
			size.y * PORTRAIT_BANDS.x, size.y * PORTRAIT_BANDS.y)
	return remap(source_y, PORTRAIT_CUTS.y, ART.get_height(), size.y * PORTRAIT_BANDS.y, size.y)

func _draw_wordmark() -> void:
	var initial_size := roundi(_wordmark_size * 1.19)
	var baseline := UI.DISPLAY.get_ascent(initial_size) + 1
	var advance := UI.DISPLAY.get_string_size("W", HORIZONTAL_ALIGNMENT_LEFT, -1, initial_size).x
	var initial := Vector2(0, baseline)
	var title := Vector2(advance - _wordmark_size * 0.08, baseline)
	var offset := Vector2(1, 3)
	_wordmark.draw_string(UI.DISPLAY, initial + offset, "W",
		HORIZONTAL_ALIGNMENT_LEFT, -1, initial_size, SHADOW)
	_wordmark.draw_string(UI.DISPLAY, title + offset, "ordcraft",
		HORIZONTAL_ALIGNMENT_LEFT, -1, _wordmark_size, SHADOW)
	_wordmark.draw_string(UI.DISPLAY, initial, "W",
		HORIZONTAL_ALIGNMENT_LEFT, -1, initial_size, Color("#eac58b"))
	_wordmark.draw_string(UI.DISPLAY, title, "ordcraft",
		HORIZONTAL_ALIGNMENT_LEFT, -1, _wordmark_size, IVORY)

func _draw() -> void:
	if _portrait:
		var cuts := [0.0, PORTRAIT_CUTS.x, PORTRAIT_CUTS.y, float(ART.get_height())]
		for index in 3:
			var top: float = cuts[index]
			var bottom: float = cuts[index + 1]
			var source := Rect2(0, top, ART.get_width(), bottom - top)
			var destination := Rect2(0, _scene_y(top), size.x, _scene_y(bottom) - _scene_y(top))
			draw_texture_rect_region(ART, destination, source)
		draw_texture_rect(_edge, Rect2(0, 0, size.x, size.y * 0.44), false)
	else:
		draw_texture_rect(ART, _art_rect, false)
		draw_texture_rect(_edge, Rect2(0, 0, size.x, minf(size.y * 0.27, 220)), false)
	draw_texture_rect(_floor, Rect2(0, size.y * 0.65, size.x, size.y * 0.35), false)
	for room in rooms:
		var center := room.position + room.size * 0.5
		if room.is_hovered() or room.has_focus():
			var wash := Vector2(room.size.x * 1.08, room.size.y * 0.92)
			draw_texture_rect(_glow, Rect2(center - wash / 2, wash), false)
		var stain := Vector2(room.size.x * 1.1, room.get_theme_font_size("font_size") * 2.9)
		draw_texture_rect(_label_shade, Rect2(center - stain / 2, stain), false)
		if room.has_focus() or room.is_hovered():
			var baseline := center + Vector2(0, room.get_theme_font_size("font_size") * 0.68)
			draw_line(baseline - Vector2(22, 0), baseline + Vector2(22, 0), BRASS, 2, true)

static func _gradient(start: Color, finish: Color, radial := false) -> GradientTexture2D:
	var gradient := Gradient.new()
	gradient.colors = PackedColorArray([start, finish])
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.width = 128 if radial else 1
	texture.height = 128
	texture.fill = GradientTexture2D.FILL_RADIAL if radial else GradientTexture2D.FILL_LINEAR
	texture.fill_from = Vector2(0.5, 0.5) if radial else Vector2.ZERO
	texture.fill_to = Vector2(1.0, 0.5) if radial else Vector2(0, 1)
	return texture
