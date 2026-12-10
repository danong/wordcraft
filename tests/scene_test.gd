extends SceneTree

const Fixture := preload("res://tests/game_fixture.gd")
const Session := preload("res://src/session.gd")
const Main := preload("res://src/main.gd")
const MAIN_SCENE := preload("res://scenes/main.tscn")

var failures := 0

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var game := MAIN_SCENE.instantiate() as Main
	game.session = Fixture.catalog_session("res://tests/fixtures/catalog_v2.json",
		"res://tests/fixtures/dictionary_v2.txt")
	Fixture.configure(game.session, "SNIPERCART")
	root.add_child(game)
	game.set_physics_process(false)

	var cell := Vector2i.ZERO
	_type_word(game, "SNIPER")
	_check(game.rack_view.candidate == "SNIPER" and game.session.rack == "SNIPERCART",
		"Typing reserves SNIPER without spending its letters")
	game._board_click(cell)
	var tower := game.session.tower_at(cell)
	_check(tower != null and game.selected == tower and game.session.rack == "CART"
		and game.rack_view.candidate.is_empty(), "Placement spends SNIPER, selects the tower and clears the draft")

	if tower != null:
		_type_word(game, "CART")
		game._board_click(cell)
		var base_interval := tower.configuration.behaviors[0].parameters.interval
		var add := _slot_button(game, "2  —")
		if add != null:
			add.mouse_entered.emit()
			_check(game.inspector._upgrade.text.begins_with("CART → SLOT 2")
				and game.inspector._upgrade.text.contains("Interval")
				and tower.upgrades[1] == null, "Hover previews CART's interval change without installing it")
			add.pressed.emit()
			_check(tower.upgrades[1] != null and tower.upgrades[1].word == "CART"
				and game.session.rack.is_empty()
				and tower.configuration.behaviors[0].parameters.interval < base_interval,
				"Slot 2 installs CART, shortens the interval and spends the draft")

		Fixture.configure(game.session, "CART")
		game._refresh()
		_type_word(game, "CART")
		var disabled_slots := 0
		for child: Node in game.inspector._tower.find_children("*", "Button", true, false):
			if child is Button and child.disabled:
				disabled_slots += 1
		_check(disabled_slots == 3, "An installed word disables all upgrade slot actions")
		game.rack_view.clear_draft()

		Fixture.configure(game.session, "RAPID")
		game._refresh()
		_type_word(game, "RAPID")
		var replace := _slot_button(game, "2  CART")
		if replace != null:
			replace.pressed.emit()
			_check(tower.upgrades[1] != null and tower.upgrades[1].word == "RAPID"
				and game.session.rack.is_empty()
				and is_equal_approx(tower.configuration.behaviors[0].parameters.interval, base_interval),
				"Dictionary-only RAPID replaces CART without applying the legacy interval bonus")

	_check_purchases(game)
	_type_word(game, "BANK")
	_check(game.rack_view.candidate == "BANK", "Restart fixture has a reserved draft")
	game.restart_button.pressed.emit()
	_check(game.session.coins == 0 and game.session.towers.is_empty()
		and game.session.rack_capacity == Session.BASE_RACK_CAPACITY
		and game.session.reroll_cost() == 0 and game.rack_view.candidate.is_empty()
		and game.selected == null and game.coin_label.text == "COINS 0",
		"Restart resets the session, draft, selection and displayed balance")

	game.free()
	quit(1 if failures > 0 else 0)

func _check_purchases(game: Main) -> void:
	var session := game.session
	var expansion := game.rack_view._expand_button
	_check(expansion.disabled and not game.reroll_button.disabled,
		"With zero coins, expansion is disabled and the free reroll is enabled")
	game.reroll_button.pressed.emit()
	_check(game.reroll_button.disabled and session.reroll_cost() > 0,
		"Using the free reroll exposes the unaffordable paid reroll")

	var capacity := session.rack_capacity
	Fixture.configure(session, "SNIPER", session.expansion_cost() + session.reroll_cost())
	game._refresh()
	_type_word(game, "SNIPER")
	_check(not expansion.disabled and not game.reroll_button.disabled,
		"Funding the purchases enables both controls")
	expansion.pressed.emit()
	_check(session.rack_capacity == capacity + 1 and game.rack_view.candidate == "SNIPER"
		and session.rack.length() == "SNIPER".length() + 1 and session.coins == session.reroll_cost(),
		"Expansion charges coins, appends a tile and preserves the draft")
	game.reroll_button.pressed.emit()
	_check(session.coins == 0 and game.rack_view.candidate.is_empty()
		and expansion.disabled and game.reroll_button.disabled
		and game.coin_label.text == "COINS 0",
		"Paid reroll clears the draft and updates affordability and balance")

	_check(Fixture.place(session, "BANK", Vector2i(1, 0)).is_empty(), "Payout fixture places BANK")
	game._refresh()
	game.wave_button.pressed.emit()
	_check(session.combat.active and expansion.disabled and game.reroll_button.disabled,
		"Starting a wave disables both purchases")
	session.combat._spawn_remaining = 0
	game._physics_process(1.0 / 60.0)
	_check(session.coins > 0 and game.note.text.contains("+%d coins" % session.coins)
		and game.coin_label.text == "COINS %d" % session.coins,
		"Wave-clear payout updates the scene message and balance")
	Fixture.configure(session, "BANK", session.coins)
	game._refresh()

func _type_word(game: Main, word: String) -> void:
	for index in word.length():
		var key := InputEventKey.new()
		key.pressed = true
		key.unicode = word.unicode_at(index)
		game._input(key)

func _slot_button(game: Main, caption: String) -> Button:
	for child in game.inspector._tower.find_children("*", "Button", true, false):
		if child is Button and child.text == caption:
			_check(not child.disabled, "Slot button is enabled for the draft")
			return child if not child.disabled else null
	_check(false, "Inspector is missing slot button '%s'" % caption)
	return null

func _check(condition: bool, description: String) -> void:
	if not condition:
		failures += 1
		printerr("FAIL scene: " + description)
