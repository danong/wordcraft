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
