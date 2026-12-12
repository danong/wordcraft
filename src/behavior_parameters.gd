class_name BehaviorParameters
extends RefCounted

var damage: float = NAN
var interval: float = NAN
var reach: float = NAN
var radius: float = NAN
var duration: float = NAN
var intensity: float = NAN
var critical: float = NAN
var coin_amount: float = NAN

static func base_value(override: float, fallback: float) -> float:
	return fallback if is_nan(override) else override


func copy() -> BehaviorParameters:
	var result := BehaviorParameters.new()
	result.damage = damage
	result.intensity = intensity
	result.interval = interval
	result.reach = reach
	result.radius = radius
	result.duration = duration
	result.critical = critical
	result.coin_amount = coin_amount
	return result

func signature() -> Array:
	return [damage, interval, reach, radius, duration, intensity, critical, coin_amount].map(
		func(value: float) -> Variant: return null if is_nan(value) else value)
