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

static func mark(target: Control, active: Callable) -> void:
	var stroke := UI.wash(0.24)
	target.draw.connect(func() -> void:
		if active.call():
			var span := target.size
			if target is Label:
				var face := target.get_theme_font("font")
				span.x = face.get_string_size(target.text, HORIZONTAL_ALIGNMENT_LEFT,
					-1, target.get_theme_font_size("font_size")).x
			target.draw_style_box(stroke, Rect2(Vector2.ZERO, span)))
