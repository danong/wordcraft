extends RefCounted

const FONT := preload("res://assets/DejaVuSansMono.ttf")
const BG := Color("#10171b")
const SURFACE := Color("#192329")
const INK := Color("#e5e8df")
const MUTED := Color("#a2b0b4")
const LINE := Color("#34434a")
const GRID := Color("#43545a")
const TRACK := Color("#70848a")
const ACCENT := Color("#a6e3bc")
const WORD := Color("#d9bd82")
const DANGER := Color("#f39c89")
const POISON := Color("#bbd98a")
const BURN := Color("#f4ae77")
const SLOW := Color("#96cced")
const STUN := Color("#c0aff4")
const KNOCKBACK := Color("#ebc891")
const LIGHTNING := Color("#f3dd8e")
const WET := Color("#83bedf")
const OIL := Color("#c9ae89")
const BLEED := Color("#f694a8")
const PULL := Color("#ddaee9")
const BEAM := Color("#85d6d0")
const AREA := Color("#9eafe9")
const MODIFIER := Color("#dfabd8")

static func effect_color(effect: String) -> Color:
	match effect:
		"poison": return POISON
		"burn": return BURN
		"slow", "chill", "freeze": return SLOW
		"stun", "root": return STUN
		"knockback", "rewind": return KNOCKBACK
		"lightning": return LIGHTNING
		"wet": return WET
		"oil": return OIL
		"bleed": return BLEED
		"pull": return PULL
		"vulnerability", "sunder", "volatile": return MODIFIER
		"contagion": return POISON
		"coins": return WORD
		"attack_rate", "damage_boost", "range_boost", "behavior_rate": return ACCENT
		_: return INK

static func status_glyph(effect: String) -> String:
	match effect:
		"poison": return "p"
		"burn": return "*"
		"slow", "chill": return "~"
		"freeze": return "#"
		"stun": return "+"
		"root": return "="
		"wet": return "w"
		"oil": return "%"
		"bleed": return "!"
		"vulnerability": return "v"
		"sunder": return "-"
		"contagion": return "c"
		"volatile": return "^"
		"pull": return ">"
		_: return ""

static func tower_color(definition: TowerDefinition) -> Color:
	if definition.behaviors.is_empty():
		return INK
	var behavior := definition.behaviors[0]
	var effect := MechanicPresentation.behavior_effect(behavior)
	if effect != "physical":
		return effect_color(effect)
	match behavior.delivery:
		"beam": return BEAM
		"aura", "pulse", "field", "swarm": return AREA
		"chain": return LIGHTNING
	return MODIFIER if behavior.piercing or behavior.overrides.critical > 0.0 or behavior.secondary != null else INK

static func label(value: String, font_size: int = 16, color: Color = INK) -> Label:
	var result := Label.new()
	result.text = value
	result.add_theme_font_size_override("font_size", font_size)
	result.add_theme_color_override("font_color", color)
	result.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return result

static func stat_tooltip(label: Label, description: String) -> void:
	if description.is_empty():
		return
	label.tooltip_text = description
	label.mouse_filter = Control.MOUSE_FILTER_PASS
	label.draw.connect(_draw_tooltip_underline.bind(label))

static func _draw_tooltip_underline(label: Label) -> void:
	var font := label.get_theme_font("font")
	var font_size := label.get_theme_font_size("font_size")
	var start := font.get_string_size(label.text.left(label.text.length() - label.text.lstrip(" ").length()),
		HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var end := minf(label.size.x, font.get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x)
	var y := floorf((label.size.y + font.get_height(font_size)) / 2.0) - 1.0
	var tint := label.get_theme_color("font_color").lerp(SURFACE, 0.45)
	for x: int in range(roundi(start), floori(end), 4):
		label.draw_rect(Rect2(x, y, 1, 1), tint)

static func style(fill: Color, border: Color) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.border_color = border
	box.set_border_width_all(1)
	box.content_margin_left = 10
	box.content_margin_right = 10
	box.content_margin_top = 5
	box.content_margin_bottom = 5
	return box

static func create() -> Theme:
	var terminal := Theme.new()
	terminal.default_font = FONT
	terminal.default_font_size = 14
	terminal.set_color("font_color", "Label", INK)
	terminal.set_color("font_color", "Button", INK)
	terminal.set_color("font_hover_color", "Button", ACCENT)
	terminal.set_color("font_pressed_color", "Button", ACCENT)
	terminal.set_color("font_disabled_color", "Button", TRACK)
	terminal.set_stylebox("normal", "Button", style(BG, LINE))
	terminal.set_stylebox("hover", "Button", style(SURFACE, TRACK))
	terminal.set_stylebox("pressed", "Button", style(SURFACE, ACCENT))
	terminal.set_stylebox("disabled", "Button", style(BG, SURFACE))
	terminal.set_stylebox("focus", "Button", style(Color.TRANSPARENT, ACCENT))
	terminal.set_stylebox("panel", "AcceptDialog", style(SURFACE, LINE))
	var window_border := style(SURFACE, LINE)
	window_border.expand_margin_top = 28.0
	terminal.set_stylebox("embedded_border", "Window", window_border)
	terminal.set_color("title_color", "Window", INK)
	terminal.set_stylebox("panel", "TooltipPanel", style(SURFACE, TRACK))
	terminal.set_color("font_color", "TooltipLabel", INK)
	var horizontal := StyleBoxLine.new()
	horizontal.color = LINE
	horizontal.thickness = 1
	var vertical := horizontal.duplicate() as StyleBoxLine
	vertical.vertical = true
	terminal.set_stylebox("separator", "HSeparator", horizontal)
	terminal.set_stylebox("separator", "VSeparator", vertical)
	terminal.set_constant("separation", "HSeparator", 1)
	terminal.set_constant("separation", "VSeparator", 1)
	return terminal

static func button(parent: Container, caption: String, callback: Callable) -> Button:
	var control := Button.new()
	control.text = caption
	control.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	if callback.is_valid():
		control.pressed.connect(callback)
	parent.add_child(control)
	return control

static func menu_panel(screen: Control, title: String, width: float = 320.0) -> VBoxContainer:
	var panel := PanelContainer.new()
	var box := style(SURFACE, LINE)
	box.content_margin_left = 24
	box.content_margin_right = 24
	box.content_margin_top = 20
	box.content_margin_bottom = 20
	panel.add_theme_stylebox_override("panel", box)
	screen.add_child(panel)
	var content := VBoxContainer.new()
	content.custom_minimum_size.x = width
	content.add_theme_constant_override("separation", 10)
	panel.add_child(content)
	content.add_child(label(title, 32))
	content.add_child(HSeparator.new())
	return content

static func command_button(parent: Container, caption: String, callback := Callable(), primary := false) -> Button:
	var control := button(parent, caption, callback)
	if not callback.is_valid():
		control.disabled = true
		control.focus_mode = Control.FOCUS_NONE
		control.mouse_default_cursor_shape = Control.CURSOR_ARROW
	control.custom_minimum_size.y = 56 if primary else 46
	control.add_theme_font_size_override("font_size", 22 if primary else 17)
	control.add_theme_color_override("font_color", ACCENT if primary else INK)
	control.add_theme_color_override("font_disabled_color", TRACK)
	control.add_theme_stylebox_override("normal", style(SURFACE, LINE) if primary else StyleBoxEmpty.new())
	control.add_theme_stylebox_override("disabled", StyleBoxEmpty.new())
	control.add_theme_stylebox_override("hover", style(SURFACE, LINE))
	var focus := style(Color("#20352d"), ACCENT)
	focus.set_border_width_all(0)
	focus.border_width_left = 3
	focus.border_width_right = 3
	control.add_theme_stylebox_override("focus", focus)
	return control

static func choice(parent: Container, title: String, description: String, action: Callable,
		locked := false) -> Button:
	var row := command_button(parent, "", action)
	row.disabled = locked
	row.custom_minimum_size = Vector2(510, 46)
	row.add_theme_stylebox_override("normal", style(BG, LINE))
	row.add_theme_stylebox_override("hover", style(SURFACE, ACCENT))
	var name_label := label(title, 16, MUTED if locked else WORD)
	var detail := label(description, 15, MUTED if locked else INK)
	for item: Label in [name_label, detail]:
		row.add_child(item)
		item.mouse_filter = Control.MOUSE_FILTER_IGNORE
		item.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		item.offset_left = 16 if item == name_label else 145
		item.offset_right = -16
		item.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.mouse_entered.connect(func() -> void:
		var focused := row.get_viewport().gui_get_focus_owner()
		if focused != null and focused.get_parent() == parent:
			focused.release_focus())
	return row
