class_name EffectResolution
extends RefCounted

const CONTROL_DAMAGE_FACTOR := 0.58
const BURN_RATE_FACTOR := 1.7
const BLEED_RATE_FACTOR := 1.15
const VOLATILE_DAMAGE_FACTOR := 2.0
const SLOW_DURATION_FACTOR := 0.85
const ROOT_DURATION_LIMIT := 0.9
const PULL_DISTANCE := 0.7
const REWIND_SECONDS := 1.25

static func control_impact_damage(attack_damage: float) -> float:
	return attack_damage * CONTROL_DAMAGE_FACTOR

static func stun_duration(duration: float) -> float:
	return minf(duration * 0.27, 0.75)

static func knockback_distance(damage: float) -> float:
	return minf(1.15, 0.20 + 0.13 * damage)

static func apply_untargeted(combat: Combat, source: TowerInstance, resolved: ResolvedBehavior) -> void:
	for effect in resolved.behavior.effects:
		if effect == "coins":
			combat.award_coins(source, resolved.parameters_for(effect).coin_amount)

static func apply(combat: Combat, enemy: Combat.Enemy, resolved: ResolvedBehavior,
		damage: float, source: TowerInstance, control_impact: bool = false,
		center: Vector2 = Vector2.ZERO, critical := false) -> void:
	var effects := resolved.behavior.effects
	var status := enemy.status
	for effect in effects:
		if not combat.enemies.has(enemy):
			return
		var parameters := resolved.parameters_for(effect)
		match effect:
			"physical":
				var impact := damage * 1.30 if status.slow > 0.0 and not effects.has("slow") else damage
				combat.damage_enemy(enemy, impact, source, effect, true, critical)
			"lightning":
				combat.damage_enemy(enemy, parameters.damage, source, effect)
			"poison":
				status.apply_poison(parameters.duration, parameters.intensity, source)
			"burn":
				status.apply_burn(parameters.duration, parameters.intensity * BURN_RATE_FACTOR, source)
			"bleed":
				status.apply_bleed(parameters.duration, parameters.intensity * BLEED_RATE_FACTOR, source)
			"slow":
				status.slow = maxf(status.slow, parameters.duration * SLOW_DURATION_FACTOR)
			"stun":
				status.stun = maxf(status.stun, stun_duration(parameters.duration))
			"chill":
				status.apply_chill(parameters.duration)
			"wet":
				status.wet = maxf(status.wet, parameters.duration)
			"oil":
				status.oil = maxf(status.oil, parameters.duration)
			"vulnerability":
				status.vulnerability = maxf(status.vulnerability, parameters.duration)
			"sunder":
				status.sunder = maxf(status.sunder, parameters.duration)
			"root":
				status.root = maxf(status.root, minf(parameters.duration, ROOT_DURATION_LIMIT))
			"contagion":
				status.contagion = maxf(status.contagion, parameters.duration)
			"volatile":
				status.apply_volatile(parameters.duration, parameters.intensity * VOLATILE_DAMAGE_FACTOR, source)
			"pull":
				if status.root <= 0.0:
					_displace(combat, enemy, _pull_progress(enemy, center), effect)
			"rewind":
				_displace(combat, enemy, maxf(0.0, enemy.progress - enemy.speed * REWIND_SECONDS), effect)
			"knockback":
				if status.root <= 0.0:
					_displace(combat, enemy, maxf(0.0, enemy.progress - knockback_distance(damage * resolved.displacement_damage_scale)), effect)
	if control_impact and resolved.control_impact:
		combat.damage_enemy(enemy, control_impact_damage(damage), source, effects[0], true)

static func _pull_progress(enemy: Combat.Enemy, center: Vector2) -> float:
	if enemy.route.size() < 2:
		return enemy.progress
	# Project onto the portion of the route the enemy can reach in one pull.
	var low := maxf(0.0, enemy.progress - PULL_DISTANCE)
	var high := minf(float(enemy.route.size() - 1) - 0.001, enemy.progress + PULL_DISTANCE)
	var best := enemy.position.distance_squared_to(center)
	var progress := enemy.progress
	for index in range(floori(low), floori(high) + 1):
		var start := enemy.route[index]
		var end := enemy.route[index + 1]
		var segment := end - start
		if segment.is_zero_approx():
			continue
		var candidate := clampf(float(index) + (center - start).dot(segment) / segment.length_squared(),
			maxf(low, index), minf(high, index + 1))
		var distance := start.lerp(end, candidate - index).distance_squared_to(center)
		if distance < best:
			best = distance
			progress = candidate
	return progress

static func _displace(combat: Combat, enemy: Combat.Enemy, progress: float, effect: String) -> void:
	if enemy.route.size() < 2 or is_equal_approx(enemy.progress, progress):
		return
	var origin := enemy.position
	enemy.progress = progress
	enemy.sync_position()
	combat.add_visual(origin, enemy.position, effect, effect)
