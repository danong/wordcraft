extends RefCounted

const BOOK := preload("res://assets/DejaVuSerif.ttf")
const BRUSH := preload("res://assets/brush.png")
const BLOOM := preload("res://assets/bloom.png")
static var still := false
const FONT := preload("res://assets/DejaVuSansMono.ttf")
const DISPLAY := preload("res://assets/DejaVuSerifCondensed-Bold.ttf")
const WASH := Color("#dce9df")
const BG := Color("#f3efe4")
const SURFACE := Color("#fffdf6")
const INK := Color("#252c30")
const MUTED := Color("#5e605a")
const LINE := Color("#c8c2b2")
const GRID := Color("#a7a391")
const TRACK := Color("#727569")
const ACCENT := Color("#166457")
const WORD := Color("#895716")
const DANGER := Color("#a33527")
const POISON := Color("#53691f")
const BURN := Color("#b34812")
const SLOW := Color("#245d91")
const STUN := Color("#62448c")
const KNOCKBACK := Color("#87501b")
const LIGHTNING := Color("#906306")
const WET := Color("#146782")
const OIL := Color("#745330")
const BLEED := Color("#a32949")
const PULL := Color("#814080")
const BEAM := Color("#006963")
const AREA := Color("#485593")
const MODIFIER := Color("#883866")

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
	if font_size in [15, 16]:
		result.add_theme_font_override("font", BOOK)
	if font_size >= 17:
		result.add_theme_font_override("font", DISPLAY)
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
	box.set_corner_radius_all(2)
	box.border_color = border
	box.set_border_width_all(1)
	box.content_margin_left = 10
	box.content_margin_right = 10
	box.content_margin_top = 5
	box.content_margin_bottom = 5
	return box

static func create() -> Theme:
	var paper := Theme.new()
	paper.default_font = FONT
	paper.default_font_size = 14
	paper.set_color("font_color", "Label", INK)
	paper.set_stylebox("disabled", "Button", style(BG, SURFACE))
	paper.set_stylebox("panel", "AcceptDialog", style(SURFACE, LINE))
	var window_border := style(SURFACE, LINE)
	window_border.expand_margin_top = 28.0
	paper.set_stylebox("embedded_border", "Window", window_border)
	paper.set_color("title_color", "Window", INK)
	paper.set_stylebox("panel", "TooltipPanel", style(SURFACE, TRACK))
	paper.set_color("font_color", "TooltipLabel", INK)
	var horizontal := StyleBoxLine.new()
	horizontal.color = LINE
	horizontal.thickness = 1
	var vertical := horizontal.duplicate() as StyleBoxLine
	vertical.vertical = true
	paper.set_stylebox("separator", "HSeparator", horizontal)
	paper.set_stylebox("separator", "VSeparator", vertical)
	paper.set_constant("separation", "HSeparator", 1)
	paper.set_constant("separation", "VSeparator", 1)
	var focus := style(Color.TRANSPARENT, ACCENT)
	focus.set_border_width_all(0)
	focus.border_width_bottom = 2
	for kind in ["Button", "OptionButton", "CheckButton", "CheckBox", "LineEdit", "TextEdit"]:
		paper.set_color("font_color", kind, INK)
		paper.set_color("font_focus_color", kind, INK)
		paper.set_color("font_hover_color", kind, ACCENT)
		paper.set_color("font_hover_pressed_color", kind, ACCENT)
		paper.set_color("font_pressed_color", kind, ACCENT)
		paper.set_color("font_disabled_color", kind, TRACK)
		paper.set_stylebox("normal", kind, style(SURFACE, LINE))
		paper.set_stylebox("hover", kind, style(WASH, ACCENT))
		paper.set_stylebox("pressed", kind, style(WASH, INK))
		paper.set_stylebox("focus", kind, focus)
		paper.set_stylebox("read_only", kind, style(BG, LINE))
		paper.set_color("font_placeholder_color", kind, MUTED)
		paper.set_color("caret_color", kind, ACCENT)
		paper.set_color("selection_color", kind, ACCENT)
		paper.set_color("font_selected_color", kind, SURFACE)
	for kind in ["Button", "LineEdit", "OptionButton", "CheckButton"]:
		var rule := style(Color.TRANSPARENT, LINE)
		rule.set_border_width_all(0)
		rule.border_width_bottom = 1
		paper.set_stylebox("normal", kind, rule)
		paper.set_stylebox("disabled", kind, style(Color.TRANSPARENT, Color.TRANSPARENT))
		for state in ["hover", "pressed"]:
			paper.set_stylebox(state, kind, wash(0.21 if state == "hover" else 0.38))
	paper.set_stylebox("panel", "PopupMenu", style(SURFACE, TRACK))
	paper.set_stylebox("hover", "PopupMenu", style(WASH, WASH))
	paper.set_color("font_color", "PopupMenu", INK)
	paper.set_color("font_hover_color", "PopupMenu", ACCENT)
	paper.set_color("font_disabled_color", "PopupMenu", TRACK)
	for kind in ["VScrollBar", "HScrollBar"]:
		var track := style(BG, BG)
		track.set_content_margin_all(4)
		paper.set_stylebox("scroll", kind, track)
		for state in ["grabber", "grabber_highlight", "grabber_pressed"]:
			var thumb := style(TRACK, TRACK)
			thumb.set_content_margin_all(4)
			paper.set_stylebox(state, kind, thumb)
	paper.set_color("default_color", "RichTextLabel", INK)
	paper.set_color("selection_color", "RichTextLabel", WASH)
	paper.set_stylebox("normal", "RichTextLabel", style(SURFACE, SURFACE))
	paper.set_stylebox("panel", "ItemList", style(BG, BG))
	paper.set_color("font_color", "ItemList", INK)
	paper.set_color("font_selected_color", "ItemList", SURFACE)
	paper.set_color("font_hovered_color", "ItemList", ACCENT)
	paper.set_stylebox("hovered", "ItemList", style(WASH, WASH))
	for state in ["selected", "selected_focus"]:
		paper.set_stylebox(state, "ItemList", style(ACCENT, ACCENT))
	for kind in ["TabBar", "TabContainer"]:
		paper.set_color("font_unselected_color", kind, MUTED)
		paper.set_color("font_hovered_color", kind, ACCENT)
		paper.set_color("font_selected_color", kind, ACCENT)
		paper.set_stylebox("tab_selected", kind, stock())
		paper.set_stylebox("tab_unselected", kind, style(BG, LINE))
		paper.set_stylebox("tab_hovered", kind, style(SURFACE, ACCENT))
	return paper

static func button(parent: Container, caption: String, callback: Callable) -> Button:
	var control := Button.new()
	control.text = caption
	control.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	if callback.is_valid():
		control.pressed.connect(callback)
	parent.add_child(control)
	if caption in ["Start wave", "Next Challenge", "Start", "Resume", "Start official attempt…", "Start practice"]:
		for state in ["normal", "hover", "pressed"]:
			control.add_theme_stylebox_override(state, wash(1.0, INK if state == "normal" else ACCENT))
		for state in ["font_color", "font_hover_color", "font_focus_color", "font_pressed_color"]:
			control.add_theme_color_override(state, Color.WHITE)
	return control

static func menu_panel(screen: Control, title: String, width: float = 320.0) -> VBoxContainer:
	var panel := PanelContainer.new()
	var box := stock()
	box.border_width_left = 5
	box.border_color = ACCENT if title != "DEFEAT" else DANGER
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
	control.custom_minimum_size.y = 48
	control.alignment = HORIZONTAL_ALIGNMENT_LEFT
	control.add_theme_font_size_override("font_size", 22)
	control.add_theme_font_override("font", DISPLAY if primary else BOOK)
	for state in ["normal", "hover", "pressed", "focus", "disabled"]:
		var empty := StyleBoxEmpty.new()
		empty.content_margin_left = 68
		control.add_theme_stylebox_override(state, empty)
	return control

static func chapter(row: Button, numeral: String, note: String) -> void:
	var mark := TextureRect.new()
	mark.texture = BRUSH
	mark.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mark.show_behind_parent = true
	row.add_child(mark)
	mark.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mark.modulate = Color(ACCENT, 0)
	mark.pivot_offset.y = 24
	row.mouse_entered.connect(func() -> void:
		if row.disabled:
			return
		mark.modulate.a = 0.22
		if not still:
			mark.create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT).tween_property(mark, "scale", Vector2.ONE, 0.16).from(Vector2(0.36, 0.6)))
	row.mouse_exited.connect(func() -> void: mark.modulate.a = 0)
	row.draw.connect(func() -> void:
		var tint := TRACK if row.disabled else WORD
		row.draw_string(BOOK, Vector2(12, 30), numeral, HORIZONTAL_ALIGNMENT_RIGHT, 32, 16, tint)
		var start := 82 + int(row.get_theme_font("font").get_string_size(row.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 22).x)
		var end := row.size.x - 16
		row.draw_string(FONT, Vector2(end - 140, 29), note, HORIZONTAL_ALIGNMENT_RIGHT, 140, 13, tint)
		for x in range(start, int(end - note.length() * 8 - 10), 7):
			row.draw_circle(Vector2(x, 28), 1, GRID)
		if row.has_focus():
			row.draw_circle(Vector2(4, 24), 4, ACCENT)
			row.draw_line(Vector2(68, 41), Vector2(start - 12, 39), ACCENT, 2, true))

static func stock() -> StyleBoxFlat:
	var box := style(SURFACE, LINE)
	box.shadow_size = 7
	box.shadow_offset = Vector2(2, 5)
	box.shadow_color = Color(INK, 0.22)
	return box

static func wash(alpha: float, tint := ACCENT) -> StyleBoxTexture:
	var box := StyleBoxTexture.new()
	box.texture = BRUSH
	box.modulate_color = Color(tint, alpha)
	box.content_margin_left = 10
	box.content_margin_right = 10
	box.content_margin_top = 5
	box.content_margin_bottom = 5
	box.expand_margin_left = 4
	box.expand_margin_right = 4
	return box

static func choice(parent: Container, title: String, description: String, action: Callable,
		locked := false) -> Button:
	var row := command_button(parent, "", action)
	row.disabled = locked
	row.custom_minimum_size = Vector2(510, 46)
	row.add_theme_stylebox_override("normal", stock())
	var unavailable := stock()
	unavailable.bg_color = BG
	unavailable.shadow_size = 2
	unavailable.shadow_offset.y = 1
	row.add_theme_stylebox_override("disabled", unavailable)
	row.add_theme_stylebox_override("hover", wash(0.2))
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

static func bleed(canvas: Control, center: Vector2, radius: float, tint: Color) -> void:
	var extent := Vector2.ONE * radius
	canvas.draw_texture_rect(BLOOM, Rect2(center - extent, extent * 2), false, tint)
	for i in 4:
		var ray := Vector2.from_angle(i * 2.4 + center.x * 0.01)
		canvas.draw_circle(center + ray * radius * 1.08, radius * (0.05 + i * 0.018), tint)
