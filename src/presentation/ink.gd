extends RefCounted

const COLORS := {
	"physical": Color("252c30"),
	"fire": Color("bd4327"),
	"water": Color("22648f"),
	"ice": Color("438eaa"),
	"nature": Color("447b42"),
	"earth": Color("915f31"),
	"lightning": Color("bd8116"),
	"wind": Color("2c807b")
}
const PLATES := {
	"steam": ["water", "Fire + Water", "Damage field · 1.3 radius"],
	"freeze": ["ice", "Ice + Water", "Immobilize · 0.85s"],
	"shatter": ["ice", "Frozen + Physical", "Damage ×1.75"],
	"melt": ["water", "Fire + Ice", "Damage ×1.75"],
	"conduct": ["lightning", "Lightning + Water", "Up to 3 wet targets · 65%"],
	"overload": ["fire", "Fire + Lightning", "Area damage · 70%"],
	"wildfire": ["fire", "Fire + Nature", "Spread fire"],
	"growth": ["nature", "Nature + Water", "Spread nature"],
	"mud": ["earth", "Earth + Water", "Slow · 1.3 radius"],
	"swirl": ["wind", "Wind + pigment", "Spread pigment"],
	"dust": ["earth", "Earth + Wind", "Spread earth"],
	"fracture": ["earth", "Earth + Physical", "Damage ×1.75"]
}
const BOOK := preload("res://assets/ink/book.svg")
const STATUS := preload("res://assets/ink/status.svg")
const EFFECTS := [
	"poison",
	"burn",
	"slow",
	"freeze",
	"stun",
	"root",
	"wet",
	"oil",
	"bleed",
	"vulnerability",
	"sunder",
	"contagion",
	"volatile",
	"pull"
]
const REACTIONS := preload("res://assets/ink/reactions.svg")
const DROPS := preload("res://assets/drops.png")
const EMBLEMS := preload("res://assets/ink/emblems.svg")
const ELEMENTS := ["fire", "water", "ice", "nature", "earth", "lightning", "wind", "physical"]
static var ids := PLATES.keys()


static func color(key: String) -> Color:
	return COLORS.get(key, COLORS.physical)


static func plate(
	c: CanvasItem, atlas: Texture2D, index: int, p: Vector2, r: float, tint := Color.WHITE
) -> void:
	var columns := atlas.get_width() / 256
	var source := Rect2((index % columns) * 256, (index / columns) * 256, 256, 256)
	c.draw_texture_rect_region(atlas, Rect2(p - Vector2.ONE * r, Vector2.ONE * 2 * r), source, tint)


static func drop(c: CanvasItem, p: Vector2, r: float, direction: Vector2, ink: Color) -> void:
	var d := direction * r
	var n := d.orthogonal()
	var points := PackedVector2Array()
	for i in 16:
		var a := TAU * i / 16
		points.append(p + d * (cos(a) - 1.2 * pow(maxf(0, -cos(a)), 4)) + n * sin(a))
	c.draw_colored_polygon(points, ink)


static func mark(c: CanvasItem, p: Vector2, r: float, key: String) -> void:
	var i := ELEMENTS.find(key)
	if i >= 0:
		plate(c, EMBLEMS, i, p, r * 1.32)


static func body_radius(kind: String) -> float:
	match kind:
		"runner": return 12.0
		"tank": return 18.5
		_: return 15.0


static func creature(c: CanvasItem, p: Vector2, enemy: Combat.Enemy, angle: float) -> void:
	# The plate supplies view-dependent highlights. Rotate the remaining fraction
	# of a turn continuously so the nose follows the tangent between plates.
	var frame := roundi(angle * 32.0 / TAU)
	var turn := angle - frame * TAU / 32.0
	var index := posmod(frame, 32)
	var origin := Vector2(index % 8, floori(index / 8.0))
	var radius := body_radius(enemy.kind)
	var points := PackedVector2Array()
	var uv := PackedVector2Array()
	for corner: Vector2 in [Vector2.ZERO, Vector2.RIGHT, Vector2.ONE, Vector2.DOWN]:
		points.append(p + (corner - Vector2.ONE * 0.5).rotated(turn) * radius * 5.1)
		uv.append((origin + corner) / Vector2(8, 4))
	c.draw_colored_polygon(points, Color.WHITE, uv, DROPS)
	var state := enemy.status.elemental
	if state and state.element != "":
		var center := p + Vector2(radius, 6)
		var tint := color(state.element)
		c.draw_arc(center, 6, -PI / 2, TAU * clampf(state.gauge, 0, 1) - PI / 2, 24, tint, 1.6)
		mark(c, center, 5, state.element)
	if enemy.status.freeze > 0:
		reaction(c, p + Vector2(0, 4), 17, "freeze", 0.7)
	if enemy.status.stun > 0:
		mark(c, p + Vector2(-11, -7), 5, "lightning")


static func reaction(c: CanvasItem, p: Vector2, r: float, id: String, t: float) -> void:
	var alpha := 1 - smoothstep(0.62, 1, t)
	var scale: float = 0.5 + 0.68 * (1 - pow(1 - t, 4))
	plate(c, REACTIONS, ids.find(id), p, r * scale, Color(1, 1, 1, alpha))


static func flourish(
	c: CanvasItem, p: Vector2, r: float, id: String, t: float, pigment: Color
) -> void:
	var lift := Vector2.UP if id in ["wildfire", "growth", "steam", "dust"] else Vector2.ZERO
	var drift := Vector2.DOWN if id in ["mud", "melt", "shatter", "fracture"] else lift
	var fade := 1.0 - smoothstep(0.45, 1.0, t)
	for i in 4:
		var angle := i * 2.4
		var d := Vector2.from_angle(angle)
		if id == "swirl":
			d = d.rotated(3 * t)
		var distance: float = r * (0.36 + (1.0 - pow(1.0 - t, 3)) * (0.62 + 0.16 * (i % 3)))
		var spot := p + d * distance + drift * r * t * t
		c.draw_circle(
			spot, (0.75 + i % 3 * 0.35) * fade, Color(pigment, fade * 0.68), true, -1, true
		)
	reaction(c, p + drift * r * t * t * 0.48, r, id, t)


static func status(c: CanvasItem, p: Vector2, r: float, effect: String, tint: Color) -> void:
	var index := EFFECTS.find("slow" if effect == "chill" else effect)
	if index >= 0:
		plate(c, STATUS, index, p, r, tint)
