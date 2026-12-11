class_name CampaignAttempt
extends RefCounted

var id: String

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
		"towers": run.towers.size(), "slots": slots}
