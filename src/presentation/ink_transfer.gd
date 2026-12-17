extends Control

const UI := preload("res://src/ui_theme.gd")
const Motion := preload("res://src/presentation/motion.gd")
const Ink := preload("res://src/presentation/ink.gd")
var sources := PackedVector2Array()
var target: Control
var value: int
var progress := 0.0
var still := false


func play(points: PackedVector2Array, counter: Control, sale: int, reduced: bool) -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	sources = points
	target = counter
	value = sale
	still = reduced
	var tween := create_tween()
	tween.tween_method(_advance, 0.0, 1.0, Motion.TRANSFER)
	tween.tween_callback(queue_free)


func _advance(t: float) -> void:
	progress = t
	queue_redraw()


func _draw() -> void:
	var end := target.get_global_rect().get_center() - global_position
	if still or progress > 0.78:
		var amount := value if value else sources.size()
		draw_string(
			UI.BOOK,
			end + Vector2(-10, 28),
			"+%d" % amount,
			HORIZONTAL_ALIGNMENT_LEFT,
			-1,
			16,
			UI.WORD
		)
	if still:
		return
	var center := Vector2.ZERO
	for point in sources:
		center += point - global_position
	center /= sources.size()
	for i in sources.size():
		var start := sources[i] - global_position
		var t := clampf((progress - 0.24 * i / sources.size()) / 0.75, 0, 1)
		var radius := 5.0
		var press := progress / 0.18 if value else t / 0.18
		if press < 1:
			var half := Vector2(14, 14).lerp(Vector2(6, 3), press)
			draw_rect(Rect2(start - half, half * 2), UI.SURFACE)
			draw_rect(Rect2(start - half, half * 2), UI.LINE, false)
			draw_circle(start, 3 + 3 * press, UI.INK)
			continue
		t = (t - 0.18) / 0.82
		if value:
			if progress < 0.3:
				draw_circle(start.lerp(center, (progress - 0.18) / 0.12), 6, Ink.color("physical"))
				continue
			start = center
			radius = 10
			t = (progress - 0.3) / 0.62
		if t < 1:
			var point := start.lerp(end, t * t) - Vector2(40, 65) * sin(PI * t)
			var direction := start.direction_to(end)
			if direction != Vector2.ZERO:
				Ink.drop(self, point, radius, direction, UI.INK)
		if value:
			break
