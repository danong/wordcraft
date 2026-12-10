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
const BEAM := Color("#85d6d0")
const AREA := Color("#9eafe9")
const MODIFIER := Color("#dfabd8")

static func effect_color(effect: String) -> Color:
	match effect:
		"poison": return POISON
		"burn": return BURN
		"slow": return SLOW
		"stun": return STUN
		"knockback": return KNOCKBACK
		_: return INK

static func tower_color(definition: TowerDefinition) -> Color:
	if definition.behaviors.is_empty():
		return INK
	var behavior := definition.behaviors[0]
	for effect: String in behavior.effects:
		if effect != "physical":
			return effect_color(effect)
	match behavior.delivery:
		"beam": return BEAM
		"aura", "pulse": return AREA
	return MODIFIER if not behavior.modifier.is_empty() else INK

static func label(value: String, font_size: int = 16, color: Color = INK) -> Label:
	var result := Label.new()
	result.text = value
	result.add_theme_font_size_override("font_size", font_size)
	result.add_theme_color_override("font_color", color)
	result.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return result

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
