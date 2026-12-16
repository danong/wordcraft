extends SceneTree

const Fixture := preload("res://tests/game_fixture.gd")
const Session := preload("res://src/session.gd")

func _initialize() -> void:
	var session := Session.new(Fixture.legacy_level())
	var words: Dictionary = session.catalog
	if not session.corpus_ready or session.dictionary.size() != 79758:
		push_error("Expected the production V2 catalog and all 79,758 playable words.")
		quit(1)
		return
	for everyday: String in ["BAKED", "WALKING", "COLOR", "COLOUR"]:
		if session.definition_for(everyday) == null:
			push_error("Missing everyday dictionary word " + everyday)
			quit(1)
			return
	if session.definition_for("ZZZZZXQZZ") != null:
		push_error("Invented word accepted.")
		quit(1)
		return
	var fresh := Session.new(Session.DefaultLevel.create(), session.corpus)
	var common := fresh.corpus.common_words()
	if common.size() != 1000 or common[0] != "WAS" or common[999] != "OPPORTUNITY":
		push_error("Expected the top thousand ranked words")
		quit(1)
		return
	for capacity in range(10, 17):
		fresh.rack_capacity = capacity
		for seed_value in 20:
			fresh.rng.seed = seed_value
			fresh.rack = ""
			fresh.refill(true)
			if fresh.rack.length() != capacity or not Session.covers_five(fresh.rack, common):
				push_error("Fresh rack failed common word coverage")
				quit(1)
				return
	var opening_hints := session.hints()
	if opening_hints.is_empty():
		push_error("Opening rack has no hints.")
		quit(1)
		return
	for playable: String in opening_hints:
		if Session.remainder(session.rack, playable) == "!":
			push_error("Hint requires unavailable tiles.")
			quit(1)
			return
	var found_standard := false
	for candidate: String in session.dictionary:
		if candidate.length() <= 10 and not words.has(candidate):
			session.rack = candidate
			var rule := session.definition_for(candidate)
			found_standard = rule.entry.standard and rule.entry.score == Session.score(candidate)
			found_standard = found_standard and session.place(candidate, Vector2i(0, 0)).is_empty()
			found_standard = found_standard and session.towers[0].definition == rule
			if found_standard:
				var tower := session.towers[0]
				var base_damage := tower.configuration.behaviors[0].parameters.damage
				session.rack = candidate
				if not session.upgrade(candidate, tower.cell).is_empty() or not session.rack.is_empty() \
					or tower.configuration.behaviors[0].parameters.damage <= base_damage:
					push_error("Dictionary-only word did not provide a generic power upgrade.")
					quit(1)
					return
			break
	if not found_standard:
		push_error("Dictionary-only word did not produce a standard tower.")
		quit(1)
		return
	for representative: String in ["POISON", "FART", "FIRE", "BLIZZARD", "SNIPER", "HARPOON", \
		"TRAMPOLINE", "RAT", "AIM", "RAFT", "REALLY", "STORM", "ARROW", "FAST", "SWARM", "VOLCANO", \
		"BOMB", "LASER", "ECHO", "HOT", "ROT"]:
		if not session.dictionary.has(representative):
			push_error("Missing representative word " + representative)
			quit(1)
			return
	var legacy := GameSession.new(Fixture.legacy_level(), Fixture.mechanics_corpus())
	if not legacy.corpus_ready:
		push_error("The authored mechanics fixture could not load.")
		quit(1)
		return
	var fallback := legacy.definition_for("REALLY").behaviors[0]
	if fallback.effects != ["physical"] or fallback.delivery != "projectile" or fallback.piercing:
		push_error("REALLY should be an ordinary tower.")
		quit(1)
		return
	if not _check_utility_fixtures(legacy) or not _check_production_specialists(session):
		quit(1)
		return
	print("catalog_test: %d V2 semantic entries and canonical authored fixtures" % words.size())
	quit()

func _check_production_specialists(session: GameSession) -> bool:
	# Exercise shipped profiles without locking a word to its current classifier assignment.
	var cell := Vector2i(1, 0)
	for word: String in session.catalog:
		var rule := session.definition_for(word)
		if word.length() > Session.BASE_RACK_CAPACITY or rule.entry.standard:
			continue
		if rule.upgrade.modifiers.is_empty() and rule.upgrade.effect_factors.is_empty() \
				and rule.upgrade.added_behaviors.is_empty():
			continue
		if not Fixture.place(session, word, cell).is_empty():
			push_error("Production specialized tower could not be placed.")
			return false
		Fixture.configure(session, word)
		var preview := session.preview_upgrade(word, cell, 0)
		var tower := session.tower_at(cell)
		if preview == null or not session.upgrade(word, cell, 0).is_empty() or tower.upgrades[0] != \
			rule.upgrade:
			push_error("Production specialized upgrade could not be previewed and installed.")
			return false
		return true
	push_error("No production word supplies both specialized profiles.")
	return false

func _check_utility_fixtures(session: GameSession) -> bool:
	var expected_triggers := {
		"BANK": GameplayBehavior.Trigger.ON_WAVE_CLEAR,
		"MINT": GameplayBehavior.Trigger.PERIODIC,
		"THIEF": GameplayBehavior.Trigger.ON_ATTACK,
		"BOUNTY": GameplayBehavior.Trigger.ON_KILL,
		"HARVEST": GameplayBehavior.Trigger.ON_KILL,
		"METRONOME": GameplayBehavior.Trigger.PASSIVE,
	}
	for word: String in expected_triggers:
		var definition := session.definition_for(word)
		if definition == null or definition.entry.standard or definition.behaviors.back().trigger != \
			expected_triggers[word]:
			push_error("Missing utility behavior for " + word)
			return false
	var cell := Vector2i(1, 0)
	session.rack = "MINT"
	if not session.place("MINT", cell).is_empty():
		push_error("MINT could not be placed.")
		return false
	var tower := session.tower_at(cell)
	var initial := tower.configuration.behaviors[0].parameters
	session.rack = "RAPID"
	if not session.upgrade("RAPID", cell, 0).is_empty() or \
		tower.configuration.behaviors[0].parameters.interval >= initial.interval:
		push_error("RAPID should shorten MINT's coin interval.")
		return false
	session.rack = "GOLDEN"
	if not session.upgrade("GOLDEN", cell, 1).is_empty() or tower.configuration.behaviors.size() != 1:
		push_error("GOLDEN should reinforce the periodic income on MINT.")
		return false
	var golden := tower.configuration.behaviors[0]
	if golden.behavior.trigger != GameplayBehavior.Trigger.PERIODIC or golden.behavior.effects != \
		["coins"]:
		push_error("GOLDEN should attach periodic coin generation.")
		return false
	var before_power := tower.configuration.behaviors[0].parameters.coin_amount
	session.rack = "WALKING"
	if not session.upgrade("WALKING", cell, 2).is_empty() or \
		tower.configuration.behaviors[0].parameters.coin_amount <= before_power:
		push_error("Generic power should increase the coin amount.")
		return false
	session.rack = "COACH"
	if not session.upgrade("COACH", cell, 1).is_empty() or tower.configuration.behaviors.size() != 2:
		push_error("COACH should replace the attached GOLDEN behavior.")
		return false
	var support := tower.configuration.behaviors[1]
	if support.behavior.targeting != GameplayBehavior.Targeting.NEARBY_ALLIES or \
		support.behavior.effects != ["damage_boost"]:
		push_error("COACH should attach allied damage support.")
		return false
	return true
