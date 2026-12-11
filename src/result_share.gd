class_name ResultShare
extends RefCounted

static func outcome(result: Dictionary) -> String:
	return "Victory" if result.result == "won" else "Defeat"

static func designation(daily: Dictionary) -> String:
	return "Official" if daily.official else "Practice"

static func format(result: Dictionary) -> String:
	var daily: Dictionary = result.get("daily", {})
	var header := "WORDCRAFT CAMPAIGN"
	if not daily.is_empty():
		header = "WORDCRAFT DAILY · %s · %s" % [
			DailyChallenge.identifier(daily.date, int(daily.ruleset)), designation(daily)]
	return "%s\n%s · %d pts\n%s · %d/%d waves\nCore: %d/%d\nTowers: %d · Upgrades: %d" % [
		header, result.seed, result.score, outcome(result), result.cleared, result.length,
		result.core, result.initial, result.towers, result.slots]
