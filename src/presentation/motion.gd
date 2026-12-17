extends RefCounted

const IMPRESSION := 0.55
const TRANSFER := 0.58
const REACTION := 0.52

static func retire(mark: Control, reduced: bool) -> void:
	var tween := mark.create_tween()
	tween.tween_interval(1.6)
	if not reduced:
		tween.tween_property(mark, "modulate:a", 0.0, 0.2)
	tween.tween_callback(mark.queue_free)
