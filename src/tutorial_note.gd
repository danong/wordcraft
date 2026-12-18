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

static func mark(target: Control, active: Callable) -> void:
	var progress := [0.0]
	target.draw.connect(func() -> void:
		if not active.call():
			progress[0] = 0.0
			return
		if progress[0] == 0.0:
			progress[0] = 1.0
			if not UI.still:
				progress[0] = 0.01
				target.create_tween().tween_method(func(amount: float) -> void:
					progress[0] = amount
					target.queue_redraw(), 0.01, 1.0, 0.32)
		var span := target.size
		if target is Label:
			var face := target.get_theme_font("font")
			span.x = face.get_string_size(target.text, HORIZONTAL_ALIGNMENT_LEFT,
				-1, target.get_theme_font_size("font_size")).x
		var line := PackedVector2Array()
		for i in range(1 + maxi(2, int(64 * progress[0]))):
			var angle := -0.6 + i * 0.104
			var offset := Vector2(cos(angle), sin(angle)) * (span * 0.51 + Vector2(4, 2))
			offset.y += sin(angle * 3) + 2 * cos(angle)
			line.append(span / 2 + offset)
		target.draw_polyline(line, Color("#ab514a"), 2, true))
