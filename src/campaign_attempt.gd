class_name CampaignAttempt
extends RefCounted

const Values := preload("res://src/snapshot_values.gd")

var id: String
var daily: Dictionary = {}

static func valid_daily(data: Variant) -> bool:
	return data is Dictionary and (data.is_empty() or (DailyChallenge.valid_date(data.get("date"))
		and Values.integer(data.get("ruleset"), 1, 2147483647) and data.get("official") is bool))

func daily_key() -> String:
	return DailyChallenge.identifier(daily.date, int(daily.ruleset))

func is_official() -> bool:
	return daily.get("official", false)

func practice() -> CampaignAttempt:
	var next := CampaignAttempt.new()
	if not daily.is_empty():
		next.daily = daily.merged({"official": false}, true)
	return next

func _init(identity := "") -> void:
	id = identity if not identity.is_empty() else Crypto.new().generate_random_bytes(32).hex_encode()

func complete(run: GameSession) -> Dictionary:
	var slots := 0
	for tower: TowerInstance in run.towers:
		for upgrade: UpgradeDefinition in tower.upgrades:
			if upgrade != null:
				slots += 1
	return {"seed": run.level.seed_word, "score": GameSession.score(run.level.seed_word),
		"length": run.level.wave_count, "result": run.combat.outcome,
		"cleared": run.combat.wave if run.combat.outcome == "won" else maxi(0, run.combat.wave - 1),
		"core": run.combat.core, "initial": run.level.initial_core, "at": PlayerProfile.now(),
		"towers": run.towers.size(), "slots": slots, "daily": daily}
