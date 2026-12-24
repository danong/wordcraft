class_name MechanicPresentation
extends RefCounted

static func behavior_effect(behavior: GameplayBehavior) -> String:
	for effect: String in behavior.effects:
		if effect != "physical":
			return effect
	return "physical"
