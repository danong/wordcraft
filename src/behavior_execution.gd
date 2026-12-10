class_name BehaviorExecution
extends RefCounted

static func refresh_support(towers: Array[TowerInstance]) -> void:
	for tower in towers:
		tower.support_bonuses.clear()
	for source in towers:
		for resolved in source.configuration.behaviors:
			if resolved.behavior.trigger != GameplayBehavior.Trigger.PASSIVE or resolved.behavior.targeting != GameplayBehavior.Targeting.NEARBY_ALLIES:
				continue
			for recipient in towers:
				if source == recipient or source.cell.distance_squared_to(recipient.cell) > resolved.parameters.radius ** 2:
					continue
				for effect in resolved.behavior.effects:
					var bonus := resolved.parameters_for(effect).intensity
					recipient.support_bonuses[effect] = recipient.support_bonuses.get(effect, 0.0) + bonus

static func tick(combat: Combat, tower: TowerInstance, dt: float, rng: RandomNumberGenerator) -> void:
	for index in range(tower.configuration.behaviors.size()):
		var resolved := tower.configuration.behaviors[index]
		if resolved.behavior.trigger != GameplayBehavior.Trigger.PERIODIC:
			continue
		var attacks := resolved.behavior.targeting == GameplayBehavior.Targeting.NEAREST_ENEMY
		var rate: float = 1.0 + tower.support_bonuses.get("behavior_rate", 0.0)
		if attacks:
			rate += tower.support_bonuses.get("attack_rate", 0.0)
		var interval := maxf(TowerConfiguration.MIN_INTERVAL, resolved.parameters.interval)
		var elapsed := dt * minf(rate, interval / TowerConfiguration.MIN_INTERVAL)
		tower.cooldowns[index] = maxf(0.0, tower.cooldowns[index] - elapsed)
		if tower.cooldowns[index] > 0.0:
			continue
		if attacks:
			if not _execute_attack(combat, tower, resolved, rng):
				continue
		elif resolved.behavior.targeting == GameplayBehavior.Targeting.NONE:
			EffectResolution.apply_untargeted(combat, tower, resolved)
		else:
			continue
		tower.cooldowns[index] = interval

static func dispatch_event(combat: Combat, event: GameplayEvent, towers: Array[TowerInstance]) -> void:
	if event.kind != GameplayEvent.Kind.KILL and event.kind != GameplayEvent.Kind.WAVE_CLEAR:
		return
	for tower in towers:
		for resolved in tower.configuration.behaviors:
			var behavior := resolved.behavior
			if event.kind == GameplayEvent.Kind.WAVE_CLEAR:
				if behavior.trigger != GameplayBehavior.Trigger.ON_WAVE_CLEAR:
					continue
			else:
				if behavior.trigger != GameplayBehavior.Trigger.ON_KILL:
					continue
				if behavior.targeting == GameplayBehavior.Targeting.NEARBY_DEATH:
					if Vector2(tower.cell).distance_squared_to(event.target.position) > resolved.parameters.radius ** 2:
						continue
				elif behavior.targeting != GameplayBehavior.Targeting.NONE or event.source != tower:
					continue
			EffectResolution.apply_untargeted(combat, tower, resolved)

static func _execute_attack(combat: Combat, tower: TowerInstance, resolved: ResolvedBehavior,
		rng: RandomNumberGenerator) -> bool:
	var behavior := resolved.behavior
	if behavior.targeting != GameplayBehavior.Targeting.NEAREST_ENEMY or behavior.delivery.is_empty() or behavior.effects.is_empty():
		return false
	var parameters := resolved.parameters
	var reach: float = parameters.reach * (1.0 + tower.support_bonuses.get("range_boost", 0.0))
	var hit := AttackDelivery.select(Vector2(tower.cell), reach, parameters.radius,
		behavior.delivery, resolved.piercing, behavior.effects[0], combat.enemies)
	if hit == null:
		return false
	for listener in tower.configuration.behaviors:
		if listener.behavior.trigger == GameplayBehavior.Trigger.ON_ATTACK:
			EffectResolution.apply_untargeted(combat, tower, listener)
	var damage_multiplier: float = 1.0 + tower.support_bonuses.get("damage_boost", 0.0)
	if damage_multiplier != 1.0:
		resolved = resolved.with_damage_multiplier(damage_multiplier)
		parameters = resolved.parameters
	var damage := parameters.damage
	if behavior.effects.has("physical") and parameters.critical > 0.0 and rng.randf() < parameters.critical:
		damage *= 1.8
	var was_poisoned := hit.target.status.poison > 0.0
	var impact := hit.target.position
	if behavior.delivery == "field":
		combat.add_field(impact, resolved, tower, damage)
		return true
	var center := impact if behavior.delivery == "pulse" else Vector2(tower.cell)
	if behavior.delivery == "swarm" or behavior.delivery == "chain":
		var origin := Vector2(tower.cell)
		for enemy in hit.targets:
			combat.add_visual(origin, enemy.position, behavior.delivery, behavior.effects[0])
			if behavior.delivery == "chain":
				origin = enemy.position
	else:
		combat.attacks.append(hit.visual)
	_apply_hits(combat, tower, resolved, hit.targets, damage, center)
	for secondary in resolved.secondaries:
		_execute_secondary(combat, tower, secondary, hit, was_poisoned, impact)
	return true

static func pulse_field(combat: Combat, field: Combat.GroundField) -> void:
	var targets: Array[Combat.Enemy] = []
	var radius := field.resolved.parameters.radius
	for enemy in combat.enemies:
		if enemy.position.distance_to(field.position) <= radius:
			targets.append(enemy)
	combat.add_visual(field.position, field.position, "pulse", field.resolved.behavior.effects[0], radius)
	_apply_hits(combat, field.source, field.resolved, targets, field.damage, field.position)

static func _apply_hits(combat: Combat, tower: TowerInstance, resolved: ResolvedBehavior,
		targets: Array[Combat.Enemy], damage: float, center: Vector2) -> void:
	var conductor: Combat.Enemy
	var lightning := resolved.behavior.effects.has("lightning")
	var origin := Vector2.ZERO
	for enemy in targets:
		if lightning and conductor == null and enemy.status.wet > 0.0:
			conductor = enemy
			origin = enemy.position
		combat.events.append(GameplayEvent.new(GameplayEvent.Kind.HIT, combat.wave, tower, enemy))
		EffectResolution.apply(combat, enemy, resolved, damage, tower, true, center)
	if conductor == null:
		return
	var excluded := targets.duplicate()
	var arc_damage := resolved.parameters_for("lightning").damage * 0.45
	for hop in range(2):
		var neighbor := AttackDelivery.nearest(origin, 1.4, combat.enemies, excluded)
		if neighbor == null:
			break
		combat.add_visual(origin, neighbor.position, "chain", "lightning")
		combat.damage_enemy(neighbor, arc_damage, tower)
		excluded.append(neighbor)
		if neighbor.status.wet <= 0.0:
			break
		origin = neighbor.position

static func _execute_secondary(combat: Combat, tower: TowerInstance, resolved: ResolvedBehavior,
		hit: AttackDelivery.Hit, was_poisoned: bool, impact: Vector2) -> void:
	var behavior := resolved.behavior
	if behavior.trigger != GameplayBehavior.Trigger.ON_HIT or not behavior.delivery.is_empty():
		return
	if behavior.hit_condition == GameplayBehavior.HitCondition.PRIMARY_ALREADY_POISONED and not was_poisoned:
		return
	match behavior.targeting:
		GameplayBehavior.Targeting.HIT_TARGET:
			for enemy in hit.targets:
				if combat.enemies.has(enemy):
					EffectResolution.apply(combat, enemy, resolved, 0.0, tower)
		GameplayBehavior.Targeting.NEARBY_ENEMIES:
			var radius := resolved.parameters.radius
			for enemy in combat.enemies.duplicate():
				if enemy != hit.target and enemy.position.distance_to(impact) <= radius:
					EffectResolution.apply(combat, enemy, resolved, 0.0, tower)
			combat.add_visual(impact, impact, "pulse", behavior.effects[0], radius)
		GameplayBehavior.Targeting.IMPACT_AREA:
			var parameters := resolved.parameters
			for enemy in combat.enemies.duplicate():
				if enemy.position.distance_to(impact) <= parameters.radius:
					EffectResolution.apply(combat, enemy, resolved, parameters.damage, tower)
			combat.add_visual(impact, impact, "splash", behavior.effects[0], parameters.radius)
