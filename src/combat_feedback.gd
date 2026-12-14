extends RefCounted

# Presentation time continues through the last kill, even after Session clears attacks.
const LIMIT := 96
const Palette := preload("res://src/ui_theme.gd")

class Shot:
	var attack: Combat.Attack
	var age := 0.0
	var duration := 0.2

class Flash:
	var age := 0.0
	var effect: String

class Hit:
	var position: Vector2
	var fraction := 0.0
	var critical := false
	var dead := false
	var age := 0.0
	var effect: String

var shots: Array[Shot] = []
var hits: Dictionary[Combat.Enemy, Hit] = {}
var flashes: Dictionary[Vector2i, Flash] = {}
var clear_time := 0.0

func bind(combat: Combat) -> void:
	combat.impact.connect(_impact)
	combat.launched.connect(_launch)
	combat.fired.connect(_fire)

func reset() -> void:
	shots.clear()
	hits.clear()
	flashes.clear()
	clear_time = 0.0

func _fire(cell: Vector2i, effect: String) -> void:
	var flash := Flash.new()
	flash.effect = effect
	flashes[cell] = flash

func _launch(attack: Combat.Attack) -> void:
	var shot := Shot.new()
	shot.attack = attack
	if attack.delivery == "coins":
		shot.duration = 0.85
	elif attack.effect == "volatile":
		shot.duration = 0.32
	shot.age = -0.025 * attack.sequence
	if shots.size() >= LIMIT:
		shots.pop_front()
	shots.append(shot)

func _impact(enemy: Combat.Enemy, fraction: float, critical: bool, effect: String) -> void:
	var hit: Hit = hits.get(enemy)
	if hit == null:
		if hits.size() >= LIMIT:
			if enemy.hp > 0 and not critical:
				return
			hits.erase(hits.keys()[0])
		hit = Hit.new()
		hits[enemy] = hit
	elif effect == "tick" and enemy.hp > 0:
		return
	elif hit.age > 0.05:
		hit.fraction = 0
		hit.critical = false
	hit.position = enemy.position
	hit.age = 0
	hit.dead = enemy.hp <= 0
	hit.critical = hit.critical or critical
	hit.fraction += fraction
	hit.effect = effect

func advance(delta: float) -> bool:
	if shots.is_empty() and hits.is_empty() and flashes.is_empty() and clear_time <= 0:
		return false
	clear_time = maxf(0, clear_time - delta)
	for i in range(shots.size() - 1, -1, -1):
		var shot := shots[i]
		shot.age += delta
		if shot.age >= shot.duration:
			shots.remove_at(i)
	for enemy: Combat.Enemy in hits.keys():
		hits[enemy].age += delta
		if hits[enemy].age >= 0.26:
			hits.erase(enemy)
	for cell: Vector2i in flashes.keys():
		flashes[cell].age += delta
		if flashes[cell].age >= 0.12:
			flashes.erase(cell)
	return true

func draw_impacts(board: Control, cell_size: float, reduced: bool) -> void:
	for hit: Hit in hits.values():
		var spot: Vector2 = (hit.position + Vector2.ONE * 0.5) * cell_size
		var t: float = hit.age / 0.26
		var tint := Color(Palette.WORD if hit.critical else Palette.effect_color(hit.effect), 1 - t)
		if not reduced and hit.effect != "tick":
			var radius := (11 + 16 * minf(hit.fraction, 1)) * (1 - (1 - t) ** 3)
			Palette.bleed(board, spot, radius, Color(tint, 0.36 * (1 - t)))
		if hit.critical:
			for i in 4:
				var ray := Vector2.from_angle(i * PI / 2)
				board.draw_line(spot + ray * 10, spot + ray * (17 if reduced else 22 - t * 10), tint, 2, true)
		if reduced:
			if hit.dead:
				board.draw_arc(spot, 9, 0, TAU, 16, tint)
			continue
		if hit.dead:
			for i in 6:
				var offset := Vector2.from_angle(i * TAU / 6 + spot.x) * (5 + (1 - (1 - t) ** 2) * (10 + i % 3 * 4))
				board.draw_string(Palette.FONT, spot + offset, "·'.,:*"[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 14, tint)
		elif hit.effect != "tick" and hit.fraction >= 0.08 and t < 0.6:
			for i in (6 if hit.fraction >= 0.3 else 3):
				var ray := Vector2.from_angle(i * 2.4 + spot.y)
				board.draw_line(spot + ray * (9 + t * 12), spot + ray * (13 + t * 10), tint, 1, true)
