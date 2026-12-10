class_name BehaviorExecution
extends RefCounted

static func tick(combat: Combat, tower: TowerInstance, dt: float, rng: RandomNumberGenerator) -> void:
	for index in range(tower.configuration.behaviors.size()):
		var resolved := tower.configuration.behaviors[index]
		if resolved.behavior.trigger != GameplayBehavior.Trigger.PERIODIC:
			continue
		tower.cooldowns[index] = maxf(0.0, tower.cooldowns[index] - dt)
		if tower.cooldowns[index] == 0.0 and _execute_attack(combat, tower, resolved, rng):
			tower.cooldowns[index] = maxf(TowerConfiguration.MIN_INTERVAL, resolved.parameters.interval)

static func _execute_attack(combat: Combat, tower: TowerInstance, resolved: ResolvedBehavior,
		rng: RandomNumberGenerator) -> bool:
	var behavior := resolved.behavior
	if behavior.targeting != GameplayBehavior.Targeting.NEAREST_ENEMY or behavior.delivery.is_empty() or behavior.effects.is_empty():
		return false
	var parameters := resolved.parameters
	var hit := AttackDelivery.select(Vector2(tower.cell), parameters.reach, parameters.radius,
		behavior.delivery, behavior.modifier == "pierce", behavior.effects[0], combat.enemies)
	if hit == null:
		return false
	var damage := parameters.damage
	if behavior.effects.has("physical") and parameters.critical > 0.0 and rng.randf() < parameters.critical:
		damage *= 1.8
	var was_poisoned := hit.target.status.poison > 0.0
	var impact := hit.target.position
	for enemy in hit.targets:
		combat.events.append(GameplayEvent.new(GameplayEvent.Kind.HIT, combat.wave, tower, enemy))
		EffectResolution.apply(combat, enemy, resolved, damage, tower, true)
	for secondary in resolved.secondaries:
		_execute_secondary(combat, tower, secondary, hit, was_poisoned, impact)
	if not hit.targets.is_empty():
		combat.attacks.append(hit.visual)
	return true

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
				if enemy != hit.target and enemy.position.distance_to(hit.target.position) <= radius:
					EffectResolution.apply(combat, enemy, resolved, 0.0, tower)
			hit.visual.start = hit.target.position
			hit.visual.radius = radius
		GameplayBehavior.Targeting.IMPACT_AREA:
			var parameters := resolved.parameters
			for enemy in combat.enemies.duplicate():
				if enemy.position.distance_to(impact) <= parameters.radius:
					EffectResolution.apply(combat, enemy, resolved, parameters.damage, tower)
			var visual := Combat.Attack.new()
			visual.start = impact
			visual.end = impact
			visual.radius = parameters.radius
			visual.delivery = "pulse"
			visual.effect = behavior.effects[0]
			visual.ttl = 0.19
			combat.attacks.append(visual)
