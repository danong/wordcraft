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
const PAPER := Color("fff6df")


static func color(key: String) -> Color:
	return COLORS.get(key, COLORS.physical)


static func drop(c: CanvasItem, p: Vector2, r: float, direction: Vector2, ink: Color) -> void:
	var side := direction.orthogonal() * r
	c.draw_colored_polygon(PackedVector2Array([p - direction * r * 2.2, p + side, p - side]), ink)
	c.draw_circle(p, r, ink, true, -1, true)


static func mark(c: CanvasItem, p: Vector2, r: float, key: String) -> void:
	var ink := color(key)
	var w := maxf(1.3, r * 0.28)
	match key:
		"ice":
			for i in 3:
				var d := Vector2.from_angle(i * PI / 3) * r
				c.draw_line(p - d, p + d, ink, w, true)
		"wind":
			c.draw_arc(p, r * 0.7, -PI, 1.5, 14, ink, w, true)
			c.draw_line(p + Vector2(-r, r * 0.7), p + Vector2(0, r * 0.7), ink, w, true)
		"lightning":
			c.draw_polyline(
				PackedVector2Array(
					[
						p + Vector2(0.5, -1) * r,
						p - Vector2.RIGHT * r * 0.45,
						p + Vector2.RIGHT * r * 0.45,
						p + Vector2(-0.5, 1) * r
					]
				),
				ink,
				w,
				true
			)
		"earth":
			c.draw_rect(Rect2(p - Vector2.ONE * r * 0.72, Vector2.ONE * r * 1.44), ink)
			c.draw_line(p - Vector2.ONE * r * 0.5, p + Vector2.ONE * r * 0.5, PAPER, 1)
		"fire", "water", "nature":
			var d := Vector2.DOWN.rotated(0.66 if key == "nature" else 0.0)
			drop(c, p + d * r * 0.32, r * 0.65, d, ink)
			if key == "fire":
				drop(c, p + Vector2(0.5, 0.4) * r, r * 0.36, d, ink)
				c.draw_circle(p + d * r * 0.62, r * 0.26, PAPER)
			elif key == "nature":
				c.draw_line(p - d * r * 0.55, p + d * r, PAPER, 1)
		_:
			c.draw_circle(p, r * 0.6, ink)


static func creature(c: CanvasItem, p: Vector2, enemy: Combat.Enemy, moving: bool) -> void:
	var pose := 1 if moving and int(enemy.progress * 5 + enemy.get_instance_id() % 2) % 2 else -1
	var tank := enemy.kind == "tank"
	var runner := enemy.kind == "runner"
	var state := enemy.status.elemental
	var ink := color("physical")
	var body := ink
	if state and state.element != "":
		body = ink.lerp(color(state.element), clampf(state.gauge * 0.6, 0.15, 0.88))
	for side in [-1, 1]:
		c.draw_circle(p + Vector2(side * 4 + pose * 1.4, 7 + side * pose), 3 if tank else 2, ink)
	p.y += pose * 0.7
	if tank:
		for i in [-1, 0, 1]:
			c.draw_circle(p + Vector2(i * 6, 0), 8, ink)
			c.draw_circle(p + Vector2(i * 6, 0), 7, body)
		for i in 3:
			c.draw_line(p + Vector2(i * 3 - 5, -8), p + Vector2(i * 3 - 2, -11), ink, 1.6, true)
	elif runner:
		drop(c, p, 7.5, Vector2(0.8, 0.6), ink)
		drop(c, p, 6.5, Vector2(0.8, 0.6), body)
	else:
		c.draw_circle(p, 9, ink)
		c.draw_circle(p, 8, body)
		c.draw_circle(p + Vector2(-5, -8), 2.5, ink)
		c.draw_circle(p + Vector2(-7, -12), 1.2, ink)
	for side in [-1, 1]:
		var eye := p + Vector2(side * 3.4, -1)
		c.draw_circle(eye, 2.5, PAPER, true, -1, true)
		c.draw_circle(eye + Vector2(0.7, 0.3), 1.35, ink)
		if tank:
			c.draw_line(eye + Vector2(side * 3, -3), eye + Vector2(-side * 2, -1), ink, 1.8)
	if not tank:
		c.draw_arc(p + Vector2(0, 2), 1.8, 0, PI, 8, PAPER, 1, true)
	if state and state.element != "":
		var badge := p + Vector2(10, 6)
		c.draw_circle(badge, 5.7, PAPER)
		mark(c, badge, 5, state.element)
	if enemy.status.freeze > 0:
		c.draw_arc(p, 13, 0, TAU, 7, color("ice"), 2, true)
	if enemy.status.stun > 0:
		mark(c, p + Vector2(-11, -7), 5, "lightning")


static func reaction(c: CanvasItem, p: Vector2, r: float, id: String, t: float) -> void:
	var ink := Color(color(PLATES[id][0]), minf(1, (1 - t) * 4))
	var w := maxf(1.5, r * 0.09)
	var reach := r * (0.45 + 0.65 * sin(t * PI * 0.7))
	match id:
		"steam", "swirl", "growth":
			for i in [-1, 0, 1]:
				var path := PackedVector2Array()
				for j in 19:
					var u := j / 18.0
					var v := Vector2(i * 0.54 + 0.14 * sin(u * 7 + t * 5 + i), 0.3 - u * 1.55)
					if id == "swirl":
						v = Vector2.from_angle(u * 4 + i * TAU / 3 + t * 3) * u
					path.append(p + v * reach)
				c.draw_polyline(path, ink, w * 1.9, true)
				c.draw_polyline(path, Color(PAPER, ink.a), w, true)
				if id == "growth":
					mark(c, path[-1], r * 0.23, "nature")
		"mud":
			for i in 7:
				var q := p + Vector2((i - 3) * 0.31, sin(i * 4.0) * 0.14) * reach
				c.draw_circle(q, reach * 0.33, ink)
				if i % 2:
					c.draw_arc(q, w * 1.5, PI, TAU, 9, Color(PAPER, ink.a), w * 0.6, true)
		"melt":
			for i in [-1, 0, 1]:
				drop(
					c, p + Vector2(i * 0.5, t * 0.7 - abs(i) * 0.3) * r, r * 0.18, Vector2.DOWN, ink
				)
		"freeze":
			c.draw_arc(p, reach, 0, TAU, 7, ink, w, true)
			mark(c, p, reach * 0.8, "ice")
		"conduct":
			for i in [-1, 1]:
				var a := p + Vector2(i * 0.36, -0.15) * reach
				var b := p + Vector2(i, 0.65) * reach
				c.draw_polyline(
					PackedVector2Array([p + Vector2.UP * reach, a, a + Vector2.DOWN * w * 3, b]),
					ink,
					w,
					true
				)
				c.draw_circle(b, w * 1.5, ink)
		"fracture":
			mark(c, p, reach, "earth")
			c.draw_polyline(
				PackedVector2Array(
					[
						p - Vector2.ONE * reach,
						p + Vector2.RIGHT * w,
						p - Vector2.RIGHT * w,
						p + Vector2.ONE * reach
					]
				),
				Color(PAPER, ink.a),
				w,
				true
			)
		_:
			for i in 12:
				var d := Vector2.from_angle(i * TAU / 12)
				var q := p + d * reach * (0.7 + i % 3 * 0.16)
				if id == "dust":
					c.draw_circle(q, w * (0.6 + i % 3 * 0.4), ink)
				elif id == "wildfire":
					drop(c, q, w * 1.35, Vector2.DOWN, ink)
					c.draw_circle(q + Vector2.DOWN * w * 0.5, w * 0.7, Color(PAPER, ink.a))
				elif id == "shatter":
					c.draw_colored_polygon(
						PackedVector2Array([q, q + d * w * 3, q + d.orthogonal() * w * 2]), ink
					)
				else:
					c.draw_line(
						p + d * reach * 0.35,
						q,
						ink if i % 2 else Color(color("lightning"), ink.a),
						w,
						true
					)
