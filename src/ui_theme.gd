extends RefCounted

const Ink := preload("res://src/presentation/ink.gd")

const BOOK := preload("res://assets/DejaVuSerif.ttf")
const GOLD := Color("#ffce38")
const BLOOM := preload("res://assets/bloom.png")
const FONT := preload("res://assets/DejaVuSansMono.ttf")
const DISPLAY := preload("res://assets/DejaVuSerifCondensed-Bold.ttf")
const WASH := Color("#dce9df")
const BG := Color("#f3efe4")
const SURFACE := Color("#fffaf0")
const INK := Color("#252c30")
const MUTED := Color("#5e605a")
const RULE := Color("#94b1b6")
const LINE := Color("#c8c2b2")
const GRID := Color("#a7a391")
const TRACK := Color("#727569")
const ACCENT := Color("#166457")
const WORD := Color("#895716")
const DANGER := Color("#a33527")
const POISON := Color("#447022")
const BURN := Color("#c43819")
const SLOW := Color("#185385")
const STUN := Color("#693993")
const KNOCKBACK := Color("#87501b")
const LIGHTNING := Color("#a46a00")
const WET := Color("#00798e")
const OIL := Color("#745330")
const BLEED := Color("#b51e48")
const PULL := Color("#814080")
const BEAM := Color("#006963")
const AREA := Color("#485593")
const MODIFIER := Color("#a12c79")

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
	return behavior_color(definition.behaviors[0])

static func behavior_color(behavior: GameplayBehavior) -> Color:
	if behavior.element != "":
		return Ink.color(behavior.element)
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

static var still := false
static var phone := false

static func stat_tooltip(label: Label, description: String) -> void:
	if description.is_empty():
		return
	label.tooltip_text = description
	label.mouse_filter = Control.MOUSE_FILTER_PASS
	label.draw.connect(_draw_tooltip_underline.bind(label))
	if phone:
		label.gui_input.connect(show_explanation.bind(label))

static func show_explanation(event: InputEvent, source: Control) -> void:
	if not event is InputEventScreenTouch or event.pressed or event.canceled:
		return
	var popup := AcceptDialog.new()
	popup.title = "Wordcraft"
	popup.dialog_text = source.tooltip_text
	popup.dialog_autowrap = true
	source.add_child(popup)
	popup.confirmed.connect(popup.queue_free)
	popup.canceled.connect(popup.queue_free)
	popup.popup_centered(Vector2i(420, 220))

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
	box.set_corner_radius_all(0)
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
	for kind in ["Button", "OptionButton", "CheckButton", "LineEdit", "TabBar", "TabContainer"]:
		paper.set_font("font", kind, BOOK)
		paper.set_font_size("font_size", kind, 18 if phone and kind == "Button" else 15)
	paper.set_font("normal_font", "RichTextLabel", BOOK)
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
			var underline := rule.duplicate() as StyleBoxFlat
			underline.border_color = ACCENT if state == "hover" else INK
			underline.border_width_bottom = 2
			paper.set_stylebox(state, kind, underline)
	paper.set_stylebox("panel", "PopupMenu", style(SURFACE, TRACK))
	paper.set_stylebox("hover", "PopupMenu", style(WASH, WASH))
	paper.set_color("font_color", "PopupMenu", INK)
	paper.set_color("font_hover_color", "PopupMenu", ACCENT)
	paper.set_color("font_disabled_color", "PopupMenu", TRACK)
	for kind in ["VScrollBar", "HScrollBar"]:
		var track := style(BG, BG)
		track.set_content_margin_all(2)
		paper.set_stylebox("scroll", kind, track)
		for state in ["grabber", "grabber_highlight", "grabber_pressed"]:
			var thumb := style(GRID, GRID)
			thumb.set_content_margin_all(2)
			paper.set_stylebox(state, kind, thumb)
	paper.set_color("default_color", "RichTextLabel", INK)
	paper.set_color("selection_color", "RichTextLabel", WASH)
	paper.set_stylebox("normal", "RichTextLabel", StyleBoxEmpty.new())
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
	if phone:
		control.custom_minimum_size.y = 54
	control.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	if callback.is_valid():
		control.pressed.connect(callback)
	parent.add_child(control)
	if caption in ["Start wave", "Next Challenge", "Start", "Resume", "Start official attempt…", "Start practice"]:
		var rule := style(Color.TRANSPARENT, ACCENT)
		rule.set_border_width_all(0)
		control.add_theme_stylebox_override("normal", rule)
		control.draw.connect(func() -> void:
			if not control.disabled:
				var face := control.get_theme_font("font")
				var size := control.get_theme_font_size("font_size")
				var width := face.get_string_size(control.text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
				var center := Vector2(control.size.x / 2, control.size.y / 2 + 12)
				var half := Vector2(minf(width / 2 + 4, control.size.x / 2), 0)
				control.draw_line(center - half, center + half, ACCENT, 2))
		control.add_theme_font_override("font", DISPLAY)
		control.add_theme_color_override("font_color", ACCENT)
	return control

static func menu_panel(screen: Control, title: String, width: float = 320.0,
		bounded := false) -> VBoxContainer:
	var panel := PanelContainer.new()
	var box := stock()
	box.set_border_width_all(0)
	box.border_width_top = 2
	box.border_color = ACCENT if title != "DEFEAT" else DANGER
	box.content_margin_left = 24
	box.content_margin_right = 24
	box.content_margin_top = 20
	box.content_margin_bottom = 20
	panel.add_theme_stylebox_override("panel", box)
	head_rule(panel, 0, box.border_color)
	if phone or bounded:
		var scroll := ScrollContainer.new()
		screen.add_child(scroll)
		scroll.add_child(panel)
		scroll.follow_focus = true
		var fit := func() -> void:
			scroll.custom_minimum_size = panel.get_combined_minimum_size().min(screen.get_viewport_rect().size - Vector2(20, 24))
		panel.minimum_size_changed.connect(fit)
		screen.resized.connect(fit)
	else:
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

static func chapter(row: Button, numeral: String) -> void:
	var mark := Control.new()
	mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mark.show_behind_parent = true
	row.add_child(mark)
	mark.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	row.mouse_entered.connect(mark.queue_redraw)
	row.mouse_exited.connect(mark.queue_redraw)
	row.focus_entered.connect(mark.queue_redraw)
	row.focus_exited.connect(mark.queue_redraw)
	mark.draw.connect(func() -> void:
		if row.has_focus() or (row.is_hovered() and not row.disabled):
			var width := row.get_theme_font("font").get_string_size(row.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 22).x
			mark.draw_style_box(wash(0.60) if row.has_focus() else wash(0.15, RULE),
				Rect2(62, 10, width + 16, 29)))
	row.draw.connect(func() -> void:
		var tint := TRACK if row.disabled else WORD
		row.draw_string(BOOK, Vector2(12, 30), numeral, HORIZONTAL_ALIGNMENT_RIGHT, 32, 16, tint))

const ROMAN := ["", "I", "II", "III", "IV", "V", "VI", "VII", "VIII"]

# Containers reset the transform of direct children during layout.
static func impression(parent: Container, mark: Control, tint: Color, double: bool) -> void:
	var mount := Control.new()
	mount.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	mount.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	parent.add_child(mount)
	mount.add_child(mark)
	mark.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var fit := func() -> void: mount.custom_minimum_size = mark.get_combined_minimum_size()
	mark.minimum_size_changed.connect(fit)
	fit.call()
	mark.rotation = -0.045
	mark.pivot_offset = mark.size / 2
	mark.resized.connect(func() -> void: mark.pivot_offset = mark.size / 2)
	mark.draw.connect(func() -> void:
		var frame := Rect2(Vector2.ZERO, mark.size).grow(4)
		mark.draw_rect(frame, Color(tint, 0.84), false, 2.5, true)
		if double:
			mark.draw_rect(frame.grow(5), Color(tint, 0.65), false, 1.5, true)
		for index in 31:
			var x := fmod(index * 47.3, frame.size.x)
			var y := frame.position.y if index % 2 else frame.end.y
			mark.draw_line(Vector2(x, y), Vector2(x + 2, y), Color(SURFACE, 0.56), 1))

# Keep rules attached to the typeset row as controls resize or wrap.
static func ruled(row: Control, offset := 2.0) -> void:
	row.draw.connect(func() -> void:
		var y := row.size.y + offset
		row.draw_line(Vector2(0, y), Vector2(row.size.x, y), Color(RULE, 0.6)))

static func head_rule(sheet: Control, inset: float, pigment: Color) -> void:
	sheet.draw.connect(func() -> void:
		var left := Vector2(-inset, -inset + 5)
		sheet.draw_line(left, left + Vector2(sheet.size.x + inset * 2, 0), Color(pigment, 0.53)))

static func stock() -> StyleBoxFlat:
	var box := style(SURFACE, LINE)
	box.shadow_size = 3
	box.shadow_offset = Vector2(1, 2)
	box.shadow_color = Color(INK, 0.12)
	return box

class Marker extends StyleBox:
	var pigment: Color

	func _draw(canvas: RID, rect: Rect2) -> void:
		var left := rect.position.x
		var right := rect.end.x
		var y := rect.get_center().y
		var h := minf(8, rect.size.y * 0.29)
		if rect.size.x < 8 or h < 1:
			return
		var points := PackedVector2Array([
			Vector2(left, y+h), Vector2(left+3, y-h+1),
			Vector2(right, y-h-1), Vector2(right-2, y+h-1)])
		RenderingServer.canvas_item_add_polygon(canvas, points, PackedColorArray([pigment]))

static func highlight(label_node: Label, pigment: Color) -> void:
	var mark := Control.new()
	mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mark.show_behind_parent = true
	label_node.add_child(mark)
	mark.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var stroke := wash(0.24, pigment)
	mark.draw.connect(func() -> void:
		var font := label_node.get_theme_font("font")
		var size := label_node.get_theme_font_size("font_size")
		var span := font.get_string_size(label_node.text, HORIZONTAL_ALIGNMENT_LEFT, -1, size)
		var width := minf(mark.size.x, span.x)
		var x := (mark.size.x - width) * label_node.horizontal_alignment * 0.5
		mark.draw_style_box(stroke, Rect2(x-3, 0, width+6, mark.size.y)))

static func wash(alpha: float, tint := GOLD) -> StyleBox:
	var box := Marker.new()
	box.pigment = Color(tint, alpha)
	box.content_margin_left = 10
	box.content_margin_right = 10
	box.content_margin_top = 5
	box.content_margin_bottom = 5
	return box

# Each plate pairs a pigment with a rotational woodcut. The miniature
# uses the same silhouette without the hairline engraving.
const PLATES := {
	"Tempo": [5, ACCENT], "Focus": [4, SLOW], "Embers": [9, BURN],
	"Echo": [6, STUN], "Edge": [3, DANGER], "Fortune": [8, WORD],
	"Orbit": [12, BEAM], "Script": [7, MODIFIER],
	"Crosswords": [4, ACCENT], "Shorthand": [3, WORD], "Workshop": [8, SLOW],
	"Patron": [6, BURN], "Ballistics": [5, STUN], "Epic": [9, DANGER],
}

static func emblem(canvas: Control, id: String, center: Vector2, radius: float) -> void:
	var plate: Array = PLATES[id]
	var ink: Color = plate[1]
	var stroke := maxf(1.5, radius * 0.16)
	match id:
		"Orbit":
			canvas.draw_circle(center, radius * 0.4, ink, true, -1, true)
			canvas.draw_arc(center, radius * 0.78, 0, TAU, 32, ink, stroke * 0.58, true)
			canvas.draw_circle(center + Vector2(0.55, -0.55) * radius, radius * 0.22, ink, true, -1, true)
		"Echo":
			for i in 3:
				canvas.draw_arc(center + Vector2.LEFT * radius * 0.74, radius * (0.52 + 0.52 * i), -0.67, 0.67, 16, ink, stroke, true)
		"Tempo":
			for i in range(-2, 3):
				var offset := Vector2(i * radius * 0.36, 0)
				var bar := Vector2.DOWN * radius * (0.9 - absf(i) * 0.28)
				canvas.draw_line(center + offset - bar, center + offset + bar, ink, stroke, true)
		"Fortune":
			for i in 4:
				var ray := Vector2.from_angle(i * PI / 2)
				canvas.draw_circle(center + ray * radius * 0.48, radius * 0.4, ink, true, -1, true)
		"Script":
			for i in range(-1, 2):
				var offset := Vector2(i * 0.49, -i * 0.11) * radius
				var nib := Vector2(0.24, -0.62) * radius
				canvas.draw_line(center + offset - nib, center + offset + nib, ink, stroke * 1.65, true)
		_:
			_rosette(canvas, center, radius, ink, plate[0])
	if radius > 10:
		canvas.draw_arc(center, radius * 1.1, 0, TAU, 64, ink, 1, true)
		for i in 32:
			var ray := Vector2.from_angle(i * TAU / 32)
			canvas.draw_line(center + ray * radius * 1.18, center + ray * radius * (1.4 if i % 4 == 0 else 1.27), ink, 1, true)

static func _rosette(canvas: Control, center: Vector2, radius: float, ink: Color, petals: int) -> void:
	var points := PackedVector2Array()
	for i in range(petals * 2):
		var ray := Vector2.from_angle(i * PI / petals - PI / 2)
		points.append(center + ray * radius * (1.0 if i % 2 == 0 else 0.48))
	canvas.draw_colored_polygon(points, ink)
	canvas.draw_circle(center, radius * 0.25, SURFACE, true, -1, true)

static func printed_card(parent: Container, id: String, description: String, action: Callable,
		locked: bool, foot := "") -> Button:
	var card := Button.new()
	parent.add_child(card)
	card.custom_minimum_size = Vector2(164, 160 if foot.is_empty() else 174)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.disabled = locked or not action.is_valid()
	if action.is_valid():
		card.pressed.connect(action)
		card.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var ink: Color = PLATES[id][1]
	for state in ["normal", "disabled", "hover", "pressed", "focus"]:
		var paper := stock()
		paper.bg_color = SURFACE.lerp(ink, 0.035 if state in ["normal", "disabled"] else 0.12)
		paper.border_color = ink
		paper.set_border_width_all(2 if state in ["hover", "focus", "pressed"] else 0)
		paper.border_width_top = 1
		card.add_theme_stylebox_override(state, paper)
	card.draw.connect(func() -> void:
		var tab := Rect2(12, -3, 38, 6)
		card.draw_rect(tab, ink)
		card.draw_line(Vector2(12, 7), Vector2(card.size.x - 12, 7), Color(ink, 0.28))
		emblem(card, id, Vector2(card.size.x / 2, 40), 19)
		card.draw_line(Vector2(12, 96), Vector2(card.size.x - 12, 96), Color(ink, 0.45)))
	var caption := label(id, 18, ink)
	var detail := label(description, 15, MUTED if locked else INK)
	var footer := label(foot, 13, MUTED if locked else ACCENT)
	detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	for item: Label in [caption, detail, footer]:
		card.add_child(item)
		item.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
		item.offset_top = 69 if item == caption else (102 if item == detail else 148)
		item.offset_left = 8
		item.offset_right = -8
		item.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return card

static func stamp(target: Control, caption: String, tint: Color, animate := true) -> Label:
	var mark := label(caption, 13, tint)
	target.add_child(mark)
	mark.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	mark.set_anchors_and_offsets_preset(Control.PRESET_CENTER_RIGHT)
	mark.offset_right = -6
	mark.offset_left = -112
	mark.offset_top = -10
	mark.offset_bottom = 10
	mark.pivot_offset = Vector2(53, 10)
	mark.rotation = -0.07
	mark.draw.connect(func() -> void:
		mark.draw_rect(Rect2(Vector2.ZERO, mark.size).grow(3), tint, false, 2)
		mark.draw_rect(Rect2(Vector2.ZERO, mark.size).grow(6), Color(tint, 0.6), false))
	if animate and not still:
		var impression := mark.create_tween()
		impression.tween_property(mark, "scale", Vector2.ONE, 0.16).from(Vector2.ONE * 1.35)
		impression.parallel().tween_property(mark, "modulate:a", 1.0, 0.13).from(0.1)
	return mark

static func bleed(canvas: Control, center: Vector2, radius: float, tint: Color) -> void:
	var extent := Vector2.ONE * radius
	canvas.draw_texture_rect(BLOOM, Rect2(center - extent, extent * 2), false, tint)
	for i in 4:
		var ray := Vector2.from_angle(i * 2.4 + center.x * 0.01)
		canvas.draw_circle(center + ray * radius * 1.08, radius * (0.05 + i * 0.018), tint)
