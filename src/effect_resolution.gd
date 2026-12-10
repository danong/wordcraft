class_name EffectResolution
extends RefCounted

static func apply(combat: Combat, enemy: Combat.Enemy, resolved: ResolvedBehavior,
		damage: float, source: TowerInstance, control_impact: bool = false) -> void:
	var effects := resolved.behavior.effects
	var parameters := resolved.parameters
	var status := enemy.status
	for effect in effects:
		match effect:
			"physical":
				var impact := damage * 1.30 if status.slow > 0.0 and not effects.has("slow") else damage
				combat.damage_enemy(enemy, impact, source, true)
			"poison":
				status.apply_poison(parameters.duration, parameters.intensity, source)
			"burn":
				status.apply_burn(parameters.duration, parameters.intensity * 1.7, source)
			"slow":
				status.slow = maxf(status.slow, parameters.duration * 0.85)
			"stun":
				status.stun = maxf(status.stun, minf(parameters.duration * 0.27, 0.75))
			"knockback":
				enemy.progress = maxf(0.0, enemy.progress - minf(1.15, 0.20 + 0.13 * damage))
				enemy.sync_position()
	if control_impact and not effects.has("physical") and not effects.has("poison") and not effects.has("burn"):
		combat.damage_enemy(enemy, damage * 0.58, source, true)
