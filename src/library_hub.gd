extends Control

const UI := preload("res://src/ui_theme.gd")
const ART := preload("res://assets/placeholder_menu.png")
const BOUNDS := [Rect2(18, 200, 461, 500), Rect2(552, 245, 563, 439), Rect2(1190, 200, 464, 504)]

var illustration := TextureRect.new()
var rooms: Array[Button] = []
var stage := Control.new()

func setup(profile: PlayerProfile, open_room: Callable) -> VBoxContainer:
	var layout := VBoxContainer.new()
	add_child(layout)
	layout.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 14)
	layout.add_theme_constant_override("separation", 10)
	var header := HBoxContainer.new()
	layout.add_child(header)
	var logo := UI.label("Wordcraft", 32)
	logo.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(logo)
	layout.add_child(stage)
	stage.size_flags_vertical = Control.SIZE_EXPAND_FILL
	stage.add_child(illustration)
	illustration.texture = ART
	illustration.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	illustration.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for index in LibraryUpgrades.ROOMS.size():
		var button := Button.new()
		rooms.append(button)
		stage.add_child(button)
		var marks := ""
		for tier in 3:
			marks += "◆" if profile.library.has(str(index * 3 + tier)) else "◇"
		button.text = LibraryUpgrades.ROOMS[index] + "\n" + marks
		button.alignment = HORIZONTAL_ALIGNMENT_CENTER
		button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		button.add_theme_stylebox_override("normal", UI.style(Color.TRANSPARENT, Color.TRANSPARENT))
		var hover := UI.style(Color(1, 0.8, 0.35, 0.13), Color(1, 0.9, 0.65, 0.48))
		button.add_theme_stylebox_override("hover", hover)
		button.add_theme_stylebox_override("pressed", UI.style(Color(1, 0.8, 0.35, 0.22), UI.GOLD))
		for state in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
			button.add_theme_color_override(state, UI.SURFACE)
		button.add_theme_color_override("font_outline_color", UI.INK)
		button.add_theme_constant_override("outline_size", 8)
		button.pressed.connect(open_room.bind(index))
	stage.resized.connect(_align_art)
	_align_art.call_deferred()
	return layout

func _align_art() -> void:
	var factor := minf(stage.size.x / ART.get_width(), stage.size.y / ART.get_height())
	illustration.size = ART.get_size() * factor
	illustration.position = (stage.size - illustration.size) / 2.0
	for index in rooms.size():
		rooms[index].position = illustration.position + BOUNDS[index].position * factor
		rooms[index].size = BOUNDS[index].size * factor
