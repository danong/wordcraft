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

static func apply(combat: Combat, enemy: Combat.Enemy, resolved: ResolvedBehavior,
		damage: float, source: TowerInstance, control_impact: bool = false,
		center: Vector2 = Vector2.ZERO, critical := false) -> void:
	var effects := resolved.behavior.effects
	if resolved.behavior.element != "":
		_elemental(combat, enemy, resolved.behavior, damage, source, critical)
		return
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

static func _mark(enemy: Combat.Enemy, element: String, affinity: float, damage: float,
		source: TowerInstance, spread := false) -> String:
	var status := enemy.status
	if status.elemental == null:
		status.elemental = EnemyStatus.State.new()
	var state := status.elemental
	var duration_scale := 1.0 + float(source.support_bonuses.get("ice", 0.0))
	var dot_scale := 1.0 + float(source.support_bonuses.get("nature", 0.0))
	affinity *= 1.0 + float(source.support_bonuses.get("water", 0.0))
	if element in ["water", "lightning"]:
		affinity *= 1.0 + float(source.passives.get(element, 0.0))
	var previous := state.element
	var reaction := ""
	if spread and previous != element:
		state.element = element
		state.gauge = affinity
	else:
		reaction = state.apply(element, affinity)
	if previous != state.element:
		status.clear_element()
	if reaction == "freeze":
		state.freeze_left *= duration_scale
		status.freeze = state.freeze_left
	elif reaction == "shatter":
		status.freeze = 0
	if state.element != element:
		return reaction
	if previous == element:
		duration_scale = maxf(state.duration_scale, duration_scale)
	state.duration_scale = duration_scale
	var persistence := float(EnemyStatus.State.PERSISTENCE.get(element, 1.0))
	var duration := state.gauge * duration_scale * persistence
	match element:
		"water":
			status.wet = duration
			status.slow = duration * (1.0 + float(source.passives.get("slow", 0.0)))
		"earth":
			status.sunder = duration * (1.0 + float(source.passives.get("sunder", 0.0)))
		"fire":
			var potency := 1.0 + float(source.passives.get("burn", 0.0))
			status.apply_burn(duration, damage * 0.22 * dot_scale * potency, source)
		"ice":
			var chill_scale := 1.0 + float(source.passives.get("chill", 0.0)) if status.chill <= 0.0 else 1.0
			status.apply_chill(duration * chill_scale, duration_scale)
			state.freeze_left = status.freeze
		"lightning":
			status.stun = minf(0.18 * duration_scale, duration)
		"nature":
			var potency := 1.0 + float(source.passives.get("poison", 0.0))
			status.apply_poison(duration, damage * 0.12 * dot_scale * potency, source)
	return reaction

static func _elemental(combat: Combat, enemy: Combat.Enemy, attack: GameplayBehavior,
		damage: float, source: TowerInstance, critical := false) -> void:
	var previous := enemy.status.elemental.element if enemy.status.elemental else ""
	var element := attack.element
	var reaction := _mark(enemy, element, attack.affinity, damage, source)
	if element == "wind":
		var scale := 1.0 + float(source.passives.get("knockback", 0.0))
		var distance := minf(1.15, knockback_distance(damage) * scale)
		_displace(combat, enemy, maxf(0, enemy.progress - distance), "knockback")
	match attack.special:
		"Firestorm": reaction = "wildfire"
		"Tempest": reaction = "conduct"
		"Blizzard": reaction = "freeze"
		"Volcano": reaction = "overload"
		"Swamp": reaction = "growth"
		"Avalanche": reaction = "dust"
		"EUREKA": reaction = "conduct"
		"PHOENIX": reaction = "wildfire"
		"YEET": _displace(combat, enemy, maxf(0, enemy.progress - 1.2), "knockback")
		"MIDAS": reaction = "fracture"
		"NULL":
			damage *= 1.0 + 0.2 * enemy.status.elemental.gauge
			_mark(enemy, "", 0, damage, source, true)
	var event: Combat.Reaction
	if reaction != "":
		event = Combat.Reaction.new()
		event.id = reaction
		event.origin = enemy.position
		event.previous = previous
		event.incoming = element
		event.special = attack.special
	if reaction in ["shatter", "fracture", "melt"]:
		damage *= 1.75
	elif reaction in ["steam", "mud"]:
		var field := ResolvedBehavior.new()
		field.behavior = GameplayBehavior.new()
		field.behavior.effects.append("slow" if reaction == "mud" else "physical")
		field.parameters = BehaviorParameters.new()
		field.parameters.radius = 1.3
		field.parameters.duration = 0.75 * (1.0 + float(source.support_bonuses.get("ice", 0.0)))
		combat.add_field(enemy.position, field, source, damage * 0.24)
		event.field = combat.fields.back()
		event.field.reaction = reaction
	elif (reaction in ["conduct", "overload", "swirl", "wildfire", "growth", "dust"]
			or attack.special == "Blizzard"):
		var jumps := 0
		for other: Combat.Enemy in combat.enemies.duplicate():
			if other == enemy or enemy.position.distance_to(other.position) > 1.6:
				continue
			if reaction != "conduct":
				event.targets.append(other.position)
			match reaction:
				"conduct":
					if jumps < 3 and (other.status.wet > 0 or source.passives.has("conduct")
						or attack.special in ["Tempest", "EUREKA"]):
						combat.add_visual(enemy.position, other.position, "chain", "lightning")
						combat.damage_enemy(other, damage * 0.65, source, "lightning")
						event.targets.append(other.position)
						jumps += 1
				"overload": combat.damage_enemy(other, damage * 0.7, source, "burn")
				"freeze":
					_mark(other, "ice", 1, damage, source, true)
					other.status.freeze = 0.6 * (1.0 + float(source.support_bonuses.get("ice", 0.0)))
					other.status.elemental.freeze_left = other.status.freeze
				_:
					var carried := element if previous == "wind" else previous
					var spread: String = {"growth": "nature", "wildfire": "fire", "dust": "earth"}.get(
						reaction, carried)
					_mark(other, spread, 1, damage, source, true)
	if event:
		combat.reacted.emit(event)
	combat.damage_enemy(enemy, damage if element == "physical" else damage * 0.78,
		source, "physical", true, critical)
