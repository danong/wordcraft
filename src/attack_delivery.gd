class_name AttackDelivery
extends RefCounted

class Hit:
	extends RefCounted
	var target: Combat.Enemy
	var targets: Array[Combat.Enemy] = []
	var visual: Combat.Attack

static func select(origin: Vector2, reach: float, radius: float, delivery: String, pierce: bool, effect: String, enemies: Array[Combat.Enemy]) -> Hit:
	var target: Combat.Enemy
	var best := INF
	for enemy in enemies:
		var distance := origin.distance_to(enemy.position)
		if distance <= reach and distance < best:
			target = enemy
			best = distance
	if target == null:
		return null

	var hit := Hit.new()
	hit.target = target
	var visual := Combat.Attack.new()
	visual.start = origin
	visual.end = target.position
	visual.delivery = delivery
	visual.effect = effect
	visual.ttl = 0.19
	hit.visual = visual
	match delivery:
		"aura", "pulse":
			visual.start = origin if delivery == "aura" else target.position
			visual.radius = reach if delivery == "aura" else radius
			for enemy in enemies:
				if visual.start.distance_to(enemy.position) <= visual.radius:
					hit.targets.append(enemy)
		"beam":
			visual.end = origin + origin.direction_to(target.position) * reach
			for enemy in enemies:
				var closest := Geometry2D.get_closest_point_to_segment(enemy.position, origin, visual.end)
				if closest.distance_to(enemy.position) <= 0.31:
					hit.targets.append(enemy)
		_:
			hit.targets.append(target)
			if pierce:
				visual.end = origin + origin.direction_to(target.position) * reach
				for enemy in enemies:
					if hit.targets.size() == 3:
						break
					if enemy == target:
						continue
					var closest := Geometry2D.get_closest_point_to_segment(enemy.position, target.position, visual.end)
					if closest.distance_to(enemy.position) <= 0.32:
						hit.targets.append(enemy)
	return hit
