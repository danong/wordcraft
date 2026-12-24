extends SceneTree

const Rules := preload("res://src/elemental_rules.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var rules := Rules.new()
	assert("computer game" in Rules.definitions.SIM)
	assert(not Rules.entries.has("SIM") and not Rules.reasons.has("SIM"))
	for word: String in ["DRIP", "DRIPS", "DRIPPED", "DRIPPING"]:
		assert(rules.identity(word).element == "water")
		assert("drop" in Rules.definitions[word])
	var examples := {
		"SEASON": "nature", "SEA": "water", "CARPET": "physical", "CAR": "lightning",
		"RIP": "physical", "RIPS": "physical", "EMUS": "nature", "DUNES": "earth",
		"DAMS": "water", "ERUPTED": "fire", "AND": "physical", "THE": "physical",
		"EMU": "nature", "DUNE": "earth", "DAM": "water", "ERUPT": "fire",
		"OIL": "fire", "AUTO": "lightning", "WOULD": "physical", "EAT": "physical",
	}
	for word: String in examples:
		assert(rules.identity(word).element == examples[word])
	assert("hydrocarbons" in Rules.definitions.OIL)
	assert("burn" in Rules.definitions.ERUPT)
	assert("natural periods" in Rules.definitions.SEASON)
	assert(Rules.reasons.STABILITY == "stability → ground → earth")
	assert(not Rules.reasons.has("WOULD"))
	for word: String in Rules.entries:
		assert(Rules.reasons[word].ends_with(" → " + Rules.entries[word][0]))
	assert(Rules.affinity_label("physical", 0) == "Physical")
	var shapes := {"THAT": "aura", "BOOK": "blast", "WOULD": "beam", "AND": "projectile"}
	for word: String in shapes:
		assert(rules.identity(word).delivery == shapes[word])
	var fire := rules.identity("FIRE")
	var wind := rules.identity("WIND")
	var water := rules.identity("WATER")
	var mad := rules.identity("MAD")
	var boat := rules.identity("BOAT")
	var result := Rules.resolve(mad, boat)
	assert(result.element == "water" and result.affinity == 3 and result.power == 7.5)
	result = Rules.resolve(fire, water, wind)
	assert(result.element == "fire" and result.affinity == 9)
	assert(Rules.resolve(rules.identity("ITS"), wind, fire).special == "Firestorm")
	assert(Rules.resolve(rules.identity("NULL"), wind, fire).special == "NULL")
	assert(Rules.resolve(mad).affinity == 1)
	var state := preload("res://src/elemental_state.gd").new()
	for key: String in state.REACTIONS:
		if "physical" in key:
			continue
		var pair := key.split("/")
		for i in 2:
			state.apply(pair[i], 3)
			assert(state.apply(pair[1 - i], 1) == state.REACTIONS[key])
			assert(state.gauge == 2 and state.element == pair[i])
			state.tick(10)
			assert(state.element == "")
	state.apply("fire", 3)
	state.apply("fire", 1)
	assert(state.gauge == 3)
	state.apply("earth", 2)
	assert(state.element == "earth" and state.gauge == 2)
	assert(state.apply("physical", 0) == "fracture")
	state.apply("ice", 1)
	assert(state.apply("water", 3) == "freeze")
	assert(state.apply("physical", 0) == "shatter")
	assert(state.element == "")
	state.apply("wind", 2)
	assert(state.apply("nature", 2) == "swirl")
	const Fixture := preload("res://tests/game_fixture.gd")
	var level := preload("res://src/default_level.gd").create(CampaignBalance.parse("tiers-v9"))
	var words := ["FIRE", "WIND", "ITS", "RAT", "EAT", "NUT", "DOG", "ANT"]
	var crossing := GameSession.new(level, Fixture.local_corpus(words), false)
	crossing.coins = 10
	var line := ["FIRE", "ITS", "RAT", "EAT"]
	for i in line.size():
		assert(Fixture.place(crossing, line[i], Vector2i(6 + i, 1)).is_empty())
	var joint := crossing.tower_at(Vector2i(7, 1))
	assert(joint.configuration.behaviors[0].behavior.element == "fire")
	assert(Fixture.place(crossing, "WIND", Vector2i(7, 0)).is_empty())
	assert(Fixture.place(crossing, "NUT", Vector2i(7, 2)).is_empty())
	assert(Fixture.place(crossing, "DOG", Vector2i(7, 3)).is_empty())
	assert(joint.configuration.behaviors[0].behavior.special == "Firestorm")
	assert(Fixture.place(crossing, "ANT", Vector2i(7, 4)).is_empty())
	assert(joint.configuration.behaviors[0].behavior.special.is_empty())
	var run := GameSession.new(level, Fixture.local_corpus(), false)
	assert(Fixture.place(run, "FIRE", Vector2i(1, 1)).is_empty())
	assert(run.towers[0].configuration.behaviors[0].behavior.element == "fire")
	run.rack = "FIRETEA"
	assert(run.publish("FIRE"))
	assert(run.coins == 7 and run.rack == "TEA" and not run.publish("TEA"))
	var restored := GameSession.from_build_snapshot(run.build_snapshot(), run.corpus)
	assert(restored and restored.published and restored.coins == 7)
	assert(run.start_wave() and run.coins == 10 and run.rack == "")
	for tick in 4000:
		if run.step():
			break
	assert(not run.combat.active and run.coins == 10 and not run.published)
	assert(run.exchange() and run.coins == 0)
	run.coins = 10
	assert(not run.exchange())
	var app := preload("res://src/main.gd").new()
	var config := CampaignConfig.authored(level, "Shorthand")
	app.session = GameSession.new(level, run.corpus, false, config)
	app.session.rack = "FIRETEA"
	app.profile.placements.projectile = 49
	root.add_child(app)
	await process_frame
	var view := app.campaign
	assert(view.wave_button.text == "Start wave · +7 Ink" and view.publish_button.disabled)
	assert(not view.shop_button.visible and view.shop.perk.disabled)
	await process_frame
	var tray := view.rack_view.get_parent() as Control
	var bounds := tray.get_global_rect()
	var board := view.board.get_global_rect()
	assert(view.hint_button.text == "Hint free")
	view.hint_button.pressed.emit()
	assert(view.hint_button.disabled and view.hint_button.text == "Hint 2")
	app.session.coins = 2
	view._refresh()
	view.hint_button.pressed.emit()
	assert(app.session.coins == 0 and view.hint_button.text == "Hint 4")
	assert(app.session.request_hint().is_empty() and app.session.hint_cost == 4)
	var hinted := GameSession.from_build_snapshot(app.session.build_snapshot(), run.corpus)
	assert(hinted.hint_cost == 4 and hinted.restart().hint_cost == 0)
	hinted.coins = 4
	hinted.rack = ""
	assert(hinted.request_hint().is_empty() and hinted.coins == 4 and hinted.hint_cost == 4)
	await process_frame
	assert(view.note.visible and tray.get_global_rect() == bounds)
	view._unavailable_letter("Z")
	await process_frame
	assert(view.board.get_global_rect() == board and tray.get_global_rect() == bounds)
	for letter in "FIRE":
		var event := InputEventKey.new()
		event.pressed = true
		event.unicode = letter.unicode_at(0)
		view.rack_view.compose(event)
	await process_frame
	assert(not view.note.visible and tray.get_global_rect() == bounds)
	var labels := view.inspector.find_children("*", "Label", true, false)
	assert(labels.any(func(label: Label) -> bool: return label.text == Rules.definitions.FIRE))
	assert(labels.any(func(label: Label) -> bool: return label.text == "Build to reveal."))
	assert(not labels.any(func(label: Label) -> bool: return label.text == Rules.reasons.FIRE))
	view._board_click(Vector2i(1, 1))
	assert(app.profile.placements.projectile == 50)
	assert(view.selected == app.session.towers[0])
	assert(view.wave_button.text == "Start wave · +3 Ink")
	var events: Array[Combat.Reaction] = []
	app.session.combat.reacted.connect(func(event: Combat.Reaction) -> void: events.append(event))
	var attack := GameplayBehavior.new()
	attack.affinity = 1
	var pairs := state.REACTIONS.duplicate()
	pairs["wind/fire"] = "swirl"
	pairs["frozen/physical"] = "shatter"
	for pair: String in pairs:
		var elements := pair.split("/")
		var enemy := Combat.Enemy.new()
		enemy.status.elemental = EnemyStatus.State.new()
		if elements[0] == "frozen":
			enemy.status.elemental.freeze_left = 1
		else:
			enemy.status.elemental.apply(elements[0], 1)
		attack.element = elements[1]
		app.session.combat.enemies.append(enemy)
		EffectResolution._elemental(app.session.combat, enemy, attack, 10, view.selected)
		assert(events[-1].id == pairs[pair] and not app.session.combat.enemies.has(enemy))
		if events[-1].id in ["steam", "mud"]:
			assert(events[-1].field.reaction == events[-1].id)
	assert(events.size() == 12 and app.profile.reactions.size() == 12)
	app.session.combat.reacted.emit(events[0])
	assert(view._queue.size() == 12)
	var saved := app.profile.snapshot()
	var copy := PlayerProfile.new()
	assert(copy.restore(saved) and copy.reactions.size() == 12)
	saved.erase("reactions")
	assert(copy.restore(saved) and copy.reactions.is_empty())
	labels = view.inspector.find_children("*", "Label", true, false)
	assert(labels.any(func(label: Label) -> bool: return label.text == Rules.reasons.FIRE))
	assert(view.knowledge.mastered("TEA"))
	for letter in "TEA":
		var event := InputEventKey.new()
		event.pressed = true
		event.unicode = letter.unicode_at(0)
		view.rack_view.compose(event)
	assert(view.publish_button.visible and view.publish_button.text == "Sell · +3 Ink")
	view.publish_button.pressed.emit()
	assert(app.session.rack == "" and app.session.coins == 3)
	assert(view.publish_button.text == "Sold" and not view.shop.wildcard.disabled)
	view.shop.wildcard.pressed.emit()
	assert(app.session.rack == "?" and app.session.coins == 0)
	app.session.coins = 5
	view._refresh()
	view.shop.perk.pressed.emit()
	var options := view.shop.popup.find_children("*", "Button", true, false)
	assert(options.size() == 4 and app.session.coins == 5)
	view.shop.close()
	assert(app.session.coins == 5)
	view.shop.perk.pressed.emit()
	options = view.shop.popup.find_children("*", "Button", true, false)
	options[0].pressed.emit()
	assert(app.session.coins == 0 and app.session.perks.size() == 1 and view.shop.popup == null)
	app.queue_free()
	await process_frame
	await _phone_layout(level, run.corpus)
	quit()

func _phone_layout(level: LevelDefinition, corpus: PlayableCorpus) -> void:
	const UI := preload("res://src/ui_theme.gd")
	UI.phone = true
	var view := preload("res://src/campaign_view.gd").new()
	view.size = Vector2(560, 1244)
	view.theme = UI.create()
	view.session = GameSession.new(level, corpus, false, CampaignConfig.authored(level,"Shorthand"))
	view.session.rack_capacity = 16
	view.session.rack = "FIRESTORMICEBOOK"
	view.knowledge = WordKnowledge.new(PlayerProfile.new())
	root.add_child(view)
	view.accepting_input = true
	for i in 16:
		view.rack_view._pull(i)
	for bounds in [Vector2(560,1244), Vector2(1363,630), Vector2(764,860)]:
		view.size = bounds
		for frame in 5:
			await process_frame
		var tray := view.rack_view.get_parent() as Control
		assert(Rect2(Vector2.ZERO,bounds).encloses(tray.get_rect().grow(-1)))
		assert(not tray.get_global_rect().intersects(view.board.get_global_rect()))
		assert(view.rack_view.ink_sources().size() == 16)
	for i in 12:
		view.rack_view._return_tile(4)
	assert(view.publish_button.text == "Sell · +7 Ink")
	var point := view.board.cell_center(Vector2(1, 1))
	view._navigate(point, 2.0)
	assert(view.board.cell_at(point) == Vector2i(1, 1))
	view._fit.pressed.emit()
	var tap := InputEventScreenTouch.new()
	tap.position = point
	for down in [true, false]:
		tap.pressed = down
		view._touch_board(tap)
	assert(view.session.towers.is_empty() and view._confirm.visible)
	view._dismiss()
	assert(view.rack_view.candidate == "FIRE")
	view._target(point)
	view._confirm.pressed.emit()
	assert(view.selected != null and view._card.visible)
	view._dismiss()
	for i in 5:
		view.rack_view._pull(i)
	assert(view.rack_view.candidate == "STORM")
	view.publish_button.pressed.emit()
	assert(view.session.published and view.session.rack == "ICEBOOK")
	view.rack_view._pull(0)
	assert(view.rack_view.ink_sources().size() == 7)
	view.wave_button.pressed.emit()
	assert(view.session.coins == 14)
	view.queue_free()
	await process_frame
	UI.phone = false
