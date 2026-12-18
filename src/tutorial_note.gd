extends PanelContainer

const UI := preload("res://src/ui_theme.gd")

func _init(copy: String, width: float) -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	custom_minimum_size.x = width
	size_flags_horizontal = SIZE_SHRINK_CENTER
	var stock := UI.stock()
	stock.bg_color = Color("#f7ecd3")
	stock.border_color = Color("#ac6962")
	stock.set_border_width_all(0)
	stock.border_width_left = 2
	stock.content_margin_left = 16
	stock.content_margin_right = 14
	stock.content_margin_top = 8
	stock.content_margin_bottom = 8
	add_theme_stylebox_override("panel", stock)
	var content := VBoxContainer.new()
	content.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(content)
	var message := UI.label(copy, 16)
	message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	content.add_child(message)

func action(caption: String, callback: Callable) -> Button:
	return UI.button(get_child(0), caption, callback)

func reveal() -> void:
	if not UI.still:
		modulate.a = 0.3
		create_tween().tween_property(self, "modulate:a", 1.0, 0.24)

static func underline(label: Label, active: Callable, caption := "") -> void:
	label.draw.connect(func() -> void:
		if not active.call():
			return
		var face := label.get_theme_font("font")
		var size := label.get_theme_font_size("font_size")
		var text := label.text if caption.is_empty() else caption
		var width := face.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
		var y := label.size.y / 2 + face.get_height(size) / 2
		label.draw_line(Vector2(0, y), Vector2(width, y - 1), Color("#ac6962"), 1.6, true))

static func pointer(button: Button, active: Callable) -> void:
	button.draw.connect(func() -> void:
		if not active.call():
			return
		var tip := Vector2(-6, button.size.y / 2)
		var points := PackedVector2Array([tip + Vector2(-7, -5), tip, tip + Vector2(-7, 5)])
		button.draw_polyline(points, Color("#ac6962"), 2, true))
