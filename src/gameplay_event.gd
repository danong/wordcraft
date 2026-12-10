class_name GameplayEvent
extends RefCounted

enum Kind { HIT, KILL, WAVE_CLEAR }

var kind: Kind
var source: TowerInstance
var target: Combat.Enemy
var wave: int

func _init(event_kind: Kind, event_wave: int, tower: TowerInstance = null,
		enemy: Combat.Enemy = null) -> void:
	kind = event_kind
	wave = event_wave
	source = tower
	target = enemy
