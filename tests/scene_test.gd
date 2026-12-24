extends SceneTree

const Fixture := preload("res://tests/game_fixture.gd")
const Session := preload("res://src/session.gd")
const UI := preload("res://src/ui_theme.gd")
const Main := preload("res://src/main.gd")
const CampaignView := preload("res://src/campaign_view.gd")
const MAIN_SCENE := preload("res://scenes/main.tscn")

var failures := 0
func _initialize() -> void:
	_run.call_deferred()

func _check_coverage() -> void:
	var layer := preload("res://src/coverage_layer.gd").new()
	var size := Vector2i(160, 100)
	var circles := [Vector3(40, 50, 40), Vector3(100, 50, 40), Vector3(40, 50, 10)]
	var mask := layer._mask(size, circles)
	_check(mask.get_pixel(40, 50).a == 1 and mask.get_pixel(70, 50).a == 1
		and mask.get_pixel(70, 10).a == 0, "Coverage fills the union and preserves gaps")
	var wash := layer._wash(size, circles)
	_check(wash.get_pixel(40, 50).a == 1 and wash.get_pixel(70, 10).a == 0,
		"Pigment pools in the center and stays inside reach")
	var edge := wash.get_pixel(40, 14).a
	_check(edge > 0 and edge < 1, "The edge of the wash feathers out")
	circles.reverse()
	_check(wash.get_data() == layer._wash(size, circles).get_data(), "Overlaps preserve the strongest pigment")
	layer.update(size, circles)
	var texture := layer.texture
	layer.update(size, circles)
	_check(layer.texture == texture, "Unchanged coverage reuses the texture")
	circles.pop_front()
	layer.update(size, circles)
	_check(layer.texture != texture, "Source changes rebuild coverage")
	layer.update(size, [], Vector3(30, 50, 20))
	var preview := layer.texture
	layer.update(size, [], Vector3(60, 50, 20))
	_check(layer.texture != preview, "Moving a preview invalidates its cached wash")

func _run() -> void:
	_check_coverage()
	_check_completion_sheet()
	_check_production_previews()
	await _check_alternate_level()
	await _check_application()
	_check_tutorial()
	_check_progression()
	_check_library()
	var app := _application(Session.new(null, Fixture.local_corpus(Fixture.WORDS + ["SNIPER", "CART"])))
	var game := app.campaign
	Fixture.configure(game.session, "SNIPERCART")
	game._refresh()

	var cell := Vector2i.ZERO
	_check(not game._card_open, "No reference card on a fresh map")
	var origin := game.board.position
	_type_word(game, "SNIPER")
	_check(game._card_open and game.board.position == origin, "The reference card opens without moving the map")
	_check(game.rack_view.candidate == "SNIPER" and game.session.rack == "SNIPERCART",
		"Typing reserves SNIPER without spending its letters")
	game._board_click(cell)
	var tower := game.session.tower_at(cell)
	_check(tower != null and game.selected == tower and game.session.rack == "CART"
		and game.rack_view.candidate.is_empty(), "Placement spends SNIPER, selects the tower and clears the draft")

	_check_purchases(game)
	_type_word(game, "BANK")
	_check(game.rack_view.candidate == "BANK", "Restart fixture has a reserved draft")
	game.pause_button.pressed.emit()
	_press(app, "Restart run")
	app.dialog.get_ok_button().pressed.emit()
	game = app.campaign
	_check(game.session.ink == 0 and game.session.towers.is_empty()
		and game.session.rack_capacity == Session.BASE_RACK_CAPACITY
		and game.session.reroll_cost() == 10 and game.rack_view.candidate.is_empty()
		and game.selected == null and game.ink_label.text == "Ink 0",
		"Restart resets the session, draft, selection and displayed balance")

	app.free()
	quit(1 if failures > 0 else 0)

func _application(run: GameSession) -> Main:
	var app := MAIN_SCENE.instantiate() as Main
	app.session = run
	root.add_child(app)
	app.campaign.set_physics_process(false)
	return app

func _press(app: Main, caption: String) -> void:
	if app._overlay == null:
		_check(false, "Screen has no menu for " + caption)
		return
	for child: Node in app._overlay.find_children("*", "Button", true, false):
		var button := child as Button
		if button.text.get_slice("\n", 0).nocasecmp_to(caption) == 0 and not button.disabled:
			button.pressed.emit()
			return
	_check(false, "Enabled button exists for " + caption)

func _escape(app: Main) -> void:
	var event := InputEventKey.new()
	event.keycode = KEY_ESCAPE
	event.pressed = true
	app._input(event)

func _enter_seed(app: Main, word: String) -> void:
	app.seed_selection._entry.text = word
	app.seed_selection._validate(word)
	app.seed_selection._begin.pressed.emit()

func _check_tutorial() -> void:
	var app := MAIN_SCENE.instantiate() as Main
	var folder := "user://tutorial-test-" + CampaignAttempt.new().id
	var store := WordcraftPersistence.new(folder)
	app.persistence = store
	root.add_child(app)
	_press(app, "Skip")
	var restored_profile := PlayerProfile.new()
	store.load_profile(restored_profile)
	_check(restored_profile.tutorial_choice == "skip", "Skipping survives reload")
	_press(app, "Settings")
	_press(app, "Replay tutorial")
	_check(app.seed_selection._entry.text == "HEY", "Replay preselects HEY")
	_press(app, "Start")
	var game := app.campaign
	var run := app.session
	_check(run.is_tutorial and run.rack == "HEYFIRECAT" and game._tutorial_lesson == 0,
		"Accepting opens the authored campaign and first build note")
	_type_word(game, "FAIR")
	game._board_click(Vector2i(2, 3))
	_check(game._tutorial_lesson == 1, "An unprompted word advances the lesson")
	var restored := store.load_campaign(app.corpus, restored_profile)
	_check(restored != null and restored.is_tutorial and restored.tutorial_step == 1,
		"Checkpoint restores the first placement and note")
	_type_word(game, "TECH")
	game._board_click(Vector2i(3, 3))
	_check(game._tutorial_lesson == 2, "A second placement advances to Economy")
	game._start_wave()
	while run.combat.active:
		game._physics_process(1.0 / 60.0)
	_check(game._tutorial_lesson == 3 and run.rack == "ICEWINDART",
		"First clear offers the board-word note and next rack")
	run.dismiss_tutorial()
	var after_note := store.load_campaign(app.corpus, restored_profile)
	_check(after_note != null and after_note.tutorial_step == 4,
		"Reload does not repeat the dismissed board-word note")
	game._refresh()
	_check(game._tutorial_lesson == -1, "Dismissal ends guidance without a board word")
	for phase in [1, 2]:
		if not run.can_build():
			break
		var word: String = "WIND" if phase == 1 else "STONE"
		_type_word(game, word)
		game._board_click(Vector2i(phase + 3, 3))
		game._start_wave()
		while run.combat.active:
			game._physics_process(1.0 / 60.0)
	_check(app.screen == Main.Screen.COMPLETION and run.combat.outcome == "won"
		and "HEY" in Progression.new(app.profile, app.corpus).mastered,
		"Tutorial victory reaches the normal completion and mastery record")
	_press(app, "Next Challenge")
	app.seed_selection._entry.text = "ART"
	app.seed_selection._validate("ART")
	_press(app, "Start")
	_check(not app.session.is_tutorial and app.session.level.seed_word == "ART", "Next Challenge uses chosen seed")
	app._show_menu()
	_press(app, "Settings")
	_press(app, "Replay tutorial")
	_press(app, "Start")
	game = app.campaign
	run = app.session
	game._start_wave()
	var rewind := store.load_campaign(app.corpus, restored_profile)
	_check(rewind != null and rewind.combat.wave == 0 and rewind.tutorial_step == 3,
		"Early start rewinds combat without restoring the opening lesson")
	_check(game._tutorial_lesson == -1, "Early start clears opening guidance")
	while run.combat.active:
		game._physics_process(1.0 / 60.0)
	game._start_wave()
	while run.combat.active:
		game._physics_process(1.0 / 60.0)
	_check(app.screen == Main.Screen.COMPLETION and run.combat.outcome == "lost",
		"Starting waves without towers can end in ordinary defeat")
	app.free()
	for file in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder.path_join(file))
	DirAccess.remove_absolute(folder)

func _check_application() -> void:
	var app := MAIN_SCENE.instantiate() as Main
	var corpus := Fixture.local_corpus(Fixture.WORDS + ["FIRESTORMS"])
	app.corpus = corpus
	root.add_child(app)
	_check(app.screen == Main.Screen.MENU and app.continue_button.disabled and app.session == null,
		"Launch opens the menu without a resumable campaign")
	var initial_focus := root.gui_get_focus_owner() as Button
	_check(initial_focus != null and initial_focus.text == "New Run"
		and app.continue_button.focus_mode == Control.FOCUS_NONE, "New run owns focus at launch")
	var unavailable: Array[String] = []
	for child: Node in app._overlay.find_children("*", "Button", true, false):
		var button := child as Button
		if button.disabled and button.focus_mode == Control.FOCUS_NONE:
			unavailable.append(button.text)
	_check(unavailable == ["Continue"],
		"Unavailable menu entries are visible and skipped during keyboard navigation")
	_press(app, "Daily")
	_check(app.screen == Main.Screen.DAILY, "Daily Challenge opens from the menu")
	_escape(app)
	_check(app.screen == Main.Screen.MENU, "Escape closes Daily Challenge")
	_press(app, "Daily")
	_press(app, "Back")
	_check(app.screen == Main.Screen.MENU, "Back closes Daily Challenge")
	_press(app, "Archives")
	_press(app, "Collection")
	_check(app.screen == Main.Screen.DICTIONARY and app.dictionary_screen._rows.item_count == 0
		and app.dictionary_screen._details.text == "No discoveries", "Dictionary opens with an empty collection")
	_escape(app)
	_check(app.screen == Main.Screen.ROOM, "Escape returns to Archives")
	_escape(app)
	_press(app, "Profile")
	_check(app.screen == Main.Screen.STATISTICS, "Statistics opens from the menu")
	_press(app, "Back")
	_check(app.screen == Main.Screen.MENU, "Back closes Statistics")
	_press(app, "Settings")
	var options := app.settings_screen.speed
	_check(options.selected == 0 and options.item_count == 3, "Defaults")
	Fixture.win(app.profile, "TRAMPOLINE")
	options.select(1)
	options.item_selected.emit(1)
	_escape(app)
	_press(app, "New run")
	_check(app.screen == Main.Screen.SEED and app.get_viewport().gui_get_focus_owner() is Button,
		"New run offers a random word with Start focused")
	var selection := app.seed_selection
	for invalid: String in ["FIRESTORMSX", "F1RE", "ZZZ"]:
		selection._validate(invalid)
		_check(selection._begin.disabled, "Invalid seed cannot begin a run: " + invalid)
	for attempt in 12:
		selection._randomize()
		_check(not selection._begin.disabled and corpus.seed_word(selection._entry.text) == selection._entry.text
			and app.session == null, "Random word fills a valid seed without generating a level")
	_enter_seed(app, "  fire ")
	var game := app.campaign
	game.set_physics_process(false)
	var run := app.session
	var level := run.level
	var opening := run.rack
	var initial_rng := run.rng.state
	_check(run.corpus == corpus and level.seed_word == "FIRE" and game.phase_label.text.contains("Wave 0/4"),
		"Seed selection normalizes the seed and creates a campaign with the shared corpus")
	_check(game.speed == 2, "Run applies settings")
	_type_word(game, "FIRE")
	_escape(app)
	_check(game.rack_view.candidate.is_empty() and app.screen == Main.Screen.CAMPAIGN,
		"Escape clears the draft before pausing")
	_type_word(game, "FIRE")
	for y: int in level.size.y:
		for x: int in level.size.x:
			var cell := Vector2i(x, y)
			if game.selected == null and level.is_buildable(cell):
				game._board_click(cell)
	Fixture.configure(run, "FIRE")
	game._refresh()
	_type_word(game, "FIRE")
	var selected := game.selected
	game.pause_button.pressed.emit()
	var build_rng := run.rng.state
	game.wave_button.pressed.emit()
	game.reroll_button.pressed.emit()
	game._board_click(selected.cell)
	_check(not run.combat.active and run.rack == "FIRE" and run.rng.state == build_rng
		and game.rack_view.candidate == "FIRE", "Paused build rejects gameplay commands")
	_press(app, "Restart run")
	_check(app.dialog != null and app.dialog.visible, "Restart requires confirmation")
	_escape(app)
	_check(app.dialog == null and app.screen == Main.Screen.PAUSE, "Escape dismisses the modal first")
	_press(app, "Settings")
	_check(app.settings_screen.speed.selected == 1,
		"Settings survive navigation between entry points")
	app.settings_screen.speed.select(0)
	app.settings_screen.speed.item_selected.emit(0)
	_escape(app)
	_check(app.screen == Main.Screen.PAUSE and game.speed == 1,
		"Settings updates the retained campaign and returns to the pause overlay")
	_press(app, "Settings")
	app.settings_screen.speed.select(1)
	app.settings_screen.speed.item_selected.emit(1)
	_press(app, "Back")
	_press(app, "Main menu")
	_press(app, "New run")
	_escape(app)
	_press(app, "Continue")
	_check(app.campaign == game and app.session == run and game.selected == selected and selected != null
		and game.rack_view.candidate == "FIRE", "Continuing preserves the session, tower selection and draft")
	_escape(app)
	_check(game.selected == null and app.screen == Main.Screen.CAMPAIGN,
		"Escape clears a retained draft and selection without pausing")
	game.wave_button.pressed.emit()
	_check(run.combat.active and game.wave_button.disabled, "Scene starts the generated wave")
	for tick: int in 30:
		game._physics_process(1.0 / 60.0)
	# Native focus changes propagate through the tree while child lists are locked.
	var before_focus_loss := run.combat._spawn_clock
	app.propagate_notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	game._physics_process(1.0 / 60.0)
	_check(game.accepting_input and app.screen == Main.Screen.CAMPAIGN and app._overlay == null
		and run.combat._spawn_clock > before_focus_loss, "Focus loss leaves active combat running")
	_escape(app)
	_check(app.screen == Main.Screen.PAUSE, "Manual pause still works after focus loss")
	var spawn_clock := run.combat._spawn_clock
	var rng := run.rng.state
	var combat_rng := run.combat._rng.state
	var enemy_position := run.combat.enemies[0].position
	for iteration in 3:
		_press(app, "Main menu")
		_check(not game.is_inside_tree(), "Retained campaign is detached from the menu")
		game._physics_process(1.0 / 60.0)
		await physics_frame
		_press(app, "Continue")
		_escape(app)
		game._physics_process(1.0 / 60.0)
		game.reroll_button.pressed.emit()
		_type_word(game, "FIRE")
	_check(app.screen == Main.Screen.PAUSE and run.combat._spawn_clock == spawn_clock
		and run.rng.state == rng and run.combat._rng.state == combat_rng
		and run.combat.enemies[0].position == enemy_position and game.rack_view.candidate.is_empty()
		and game.pause_requested.get_connections().size() == 1,
		"Repeated transitions suspend ticks and commands with a single campaign connection")
	_escape(app)
	game.speed_button.pressed.emit()
	game._physics_process(1.0 / 60.0)
	_check(is_equal_approx(run.combat._spawn_clock - spawn_clock, 4.0 / 60.0), "×4 ticks")
	game.pause_button.pressed.emit()
	_press(app, "Restart run")
	app.dialog.get_ok_button().pressed.emit()
	game = app.campaign
	game.set_physics_process(false)
	_check(app.session != run and app.session.level == level and app.session.rack == opening
		and app.session.rng.state == initial_rng and not app.session.combat.active,
		"Confirmed restart deterministically replays the same generated level")
	_escape(app)
	_press(app, "Main menu")
	_press(app, "New run")
	var retained := app.session
	app.seed_selection._validate("FIRESTORMS")
	_check(app.seed_selection._details.text == "15 pts  /  10 waves",
		"Seed selection lists length, score and campaign length")
	_escape(app)
	_check(app.screen == Main.Screen.MENU and app.session == retained, "Cancelling Begin retains the unfinished run")
	_press(app, "New Run")
	_enter_seed(app, "firestorms")
	_check(app.dialog == null, "Start commits the replacement")
	_check(app.session != retained and app.session.corpus == corpus and app.session.level.seed_word == "FIRESTORMS"
		and app.session.rack == "TRAMPOLINE" and app.campaign.speed == 2,
		"A confirmed replacement gets a fresh session and reuses the corpus and settings")
	app.free()

func _check_alternate_level() -> void:
	var app := _application(Fixture.alternate_session())
	var game := app.campaign
	_check(game.session.level.size == Vector2i(8, 13) and game.phase_label.text.contains("Wave 0/2")
		and game.phase_label.text.contains("Core 9/9"), "Alternate header uses configured wave and core values")
	await process_frame
	_check(game.board.position.y >= 0 and game.board.position.y + game.board.size.y <= game.board.get_parent().size.y,
		"The tall alternate board fits between the header and rack")
	var center := game.board.cell_center(Vector2(2, 5))
	var fitted := game.board.map_rect
	_check(fitted.size.x < game.board.size.x and game.board.cell_at(Vector2.ONE).x < 0,
		"Paper margins are available for zoom but are not playable cells")
	game._navigate(center, 1.5)
	_check(game.board.cell_center(Vector2(2, 5)).is_equal_approx(center)
		and game.board.map_rect.position.x < fitted.position.x, "Wheel zoom uses the margin around its anchor")
	game._navigate(center, 10, Vector2(9000, -9000))
	_check(game.board.zoom == 2.5 and is_equal_approx(game.board.map_rect.position.x,
		maxf(fitted.position.x, game.board.pan_clearance)), "Pan can clear the card at maximum zoom")
	game._fit.pressed.emit()
	_check(game.board.map_rect.is_equal_approx(fitted) and not game._fit.visible,
		"Fit restores the original framing")
	_check(game.board.cell_at(center) == Vector2i(2, 5), "Scaled board cell centers convert back to their coordinates")
	_check(game.board.cell_at(Vector2(-1, 20)) == Vector2i(-1, -1)
		and game.board.cell_at(game.board.size + Vector2.ONE) == Vector2i(-1, -1), "Board conversion rejects points outside scaled bounds")
	_check(game.session.buildable(Vector2i(1, 2)) and not game.session.buildable(Vector2i(0, 1)),
		"Alternate placement accepts open cells and rejects route occupancy")
	_type_word(game, "TEA")
	await process_frame
	await process_frame
	_check(game._card.size.y == game.inspector.content_height() and game._card.size.y < 410,
		"A short draft fits its reference card without reserving the maximum height")
	(game.inspector._heading.get_child(-1) as Button).pressed.emit()
	game._update_hover()
	_check(not game._card_open and game.board.map_rect == fitted, "Dismissal preserves framing")
	game._board_click(Vector2i(8, 0))
	_check(game.session.towers.is_empty() and game.rack_view.candidate == "TEA",
		"Clicks outside alternate board bounds cannot place towers or spend the draft")
	game.rack_view.clear_draft()
	game._refresh()
	var screenshot := OS.get_environment("WORDCRAFT_ALT_SCREENSHOT")
	if not screenshot.is_empty():
		await RenderingServer.frame_post_draw
		var image := game.get_viewport().get_texture().get_image()
		_check(image.save_png(screenshot) == OK, "Alternate screenshot saved")
	_check(UI.effect_color("burn") != UI.effect_color("oil"), "Burn and oil use distinct inks")
	for wave: int in range(1, 3):
		_check(game.rack_view.modulate.a == 1.0, "Construction returns to full ink between waves")
		_check(not game.wave_button.disabled, "Wave button enables between waves")
		game.wave_button.pressed.emit()
		_check(game.rack_view.modulate.a < 1.0, "Construction recedes during combat")
		_check(game.phase_label.text.begins_with("Defend") and game.phase_label.text.contains("Wave %d/2" % wave),
			"Scene displays the active configured wave")
		for tick: int in 2500:
			game._physics_process(1.0 / 60.0)
			if not game.combat.active:
				break
	_check(game.phase_label.text == "Victory     Wave 2/2     Core 2/9"
		and game.note.text.is_empty(), "Scene displays configured victory and remaining core")
	_check(app.screen == Main.Screen.COMPLETION, "Victory opens campaign completion")
	_press(app, "Replay seed")
	game = app.campaign
	game.set_physics_process(false)
	_check(app.dialog == null and game.phase_label.text == "Build     Wave 0/2     Core 9/9"
		and game.session.rack.begins_with("TEARAT"), "Replay restores the alternate level without confirmation")
	game.combat.core = 1
	game.wave_button.pressed.emit()
	for tick: int in 2500:
		game._physics_process(1.0 / 60.0)
		if not game.combat.active:
			break
	_check(app.screen == Main.Screen.COMPLETION and game.phase_label.text.begins_with("Defeat"),
		"Defeat opens campaign completion")
	_press(app, "Next Challenge")
	_check(app.screen == Main.Screen.SEED and app.dialog == null, "New run skips confirmation after defeat")
	_escape(app)
	_check(app.screen == Main.Screen.MENU and app.continue_button.disabled, "Completed campaigns cannot continue")
	app.free()

func _check_purchases(game: CampaignView) -> void:
	var session := game.session
	var expansion := game.rack_view._expand_button
	_check(expansion.disabled and game.reroll_button.disabled,
		"With zero ink both purchases are disabled")
	Fixture.configure(session, "SNIPE", 3)
	game._refresh()
	_type_word(game, "SNIPE")
	game.shop.wildcard.pressed.emit()
	_type_word(game, "R")
	_check(game.rack_view.candidate == "SNIPER" and session.rack == "SNIPE?" and session.ink == 0,
		"Shop preserves draft and typing fills its wildcard")
	game.rack_view.clear_draft()
	var capacity := session.rack_capacity
	Fixture.configure(session, "SNIPER", session.expansion_cost() + session.reroll_cost())
	game._refresh()
	_type_word(game, "SNIPER")
	_check(not expansion.disabled and not game.reroll_button.disabled,
		"Funding the purchases enables both controls")
	expansion.pressed.emit()
	_check(session.rack_capacity == capacity + 1 and game.rack_view.candidate == "SNIPER"
		and session.rack.length() == "SNIPER".length() + 1 and session.ink == session.reroll_cost(),
		"Expansion charges ink, appends a tile and preserves the draft")
	game.reroll_button.pressed.emit()
	_check(session.ink == 0 and game.rack_view.candidate.is_empty()
		and expansion.disabled and game.reroll_button.disabled
		and game.ink_label.text == "Ink 0",
		"Paid reroll clears the draft and updates affordability and balance")


	Fixture.configure(session, "BANK")
	game._refresh()

func _check_production_previews() -> void:
	var app := _application(Session.new(Fixture.authored_level()))
	var game := app.campaign
	var cell := Vector2i(1, 0)
	Fixture.configure(game.session, "AIR")
	game._refresh()
	_type_word(game, "AIR")
	game._board_click(cell)
	_check(game.selected != null, "Production AIR is selected after construction")
	if game.selected == null:
		app.free()
		return

	Fixture.configure(game.session, "FIRE")
	game._refresh()
	_type_word(game, "FIRE")
	game._board_click(cell)
	_check(game.rack_view.candidate == "FIRE" and game.session.rack == "FIRE"
		and game.selected == game.session.tower_at(cell), "Selecting a tower preserves the draft and rack")
	app.free()

func _type_word(game: CampaignView, word: String) -> void:
	for index in word.length():
		var key := InputEventKey.new()
		key.pressed = true
		key.unicode = word.unicode_at(index)
		game._input(key)

func _check(condition: bool, description: String) -> void:
	if not condition:
		failures += 1
		printerr("FAIL scene: " + description)

func _check_progression() -> void:
	var app := MAIN_SCENE.instantiate() as Main
	app.corpus = Fixture.local_corpus()
	root.add_child(app)
	_press(app, "New Run")
	var setup := app.seed_selection
	_check(setup._entry.text.length() == 3 and setup.passive.text == "Shorthand"
		and setup.opening.text == setup._entry.text and setup._begin.has_focus(), "Fresh profile can start with Enter twice")
	setup._validate("FIRE")
	_check(setup._begin.disabled and setup._details.text.contains("level 2"), "Locked lengths show their requirement")
	_enter_seed(app, "TEA")
	var run := app.session
	var original := run.rack
	_check(run.config.challenge == "TEA" and original.begins_with("TEA"), "First run opens on the challenge")
	for wave in 3:
		app.campaign.wave_button.pressed.emit()
		run.combat._spawn_remaining = 0
		run.step()
	_check(app.screen == Main.Screen.COMPLETION and app.lifecycle.changes.previous_level == 1
		and app.lifecycle.changes.level == 2 and app.lifecycle.changes.limit == 4
		and app.lifecycle.changes.mastered == ["TEA"] and app.lifecycle.changes.passives == ["Workshop"],
		"Victory announces mastery, advancement and the passive")
	_press(app, "Replay Seed")
	_check(app.session.rack == original and app.session.config == run.config, "Replay freezes loadout after advancement")
	_escape(app)
	_press(app, "Main menu")
	_press(app, "Archives")
	_press(app, "Collection")
	var mastery := app.dictionary_screen.tabs.get_node("Mastery")
	var entries := PackedStringArray()
	for label: Label in mastery.find_children("*", "Label", true, false):
		entries.append(label.text)
	_check(entries.count("TEA") == 1 and "3" in entries and "10/10" in entries,
		"Mastery stamps the winning word with score and surviving core")
	_escape(app)
	_escape(app)
	_press(app, "Profile")
	_check(app._overlay.find_children("*", "Label", true, false).any(
		func(label: Label) -> bool: return label.text == "Victory"), "Statistics stamps completed wins")
	_press(app, "Back")
	_press(app, "New Run")
	setup = app.seed_selection
	_check(setup._entry.text.length() == 4, "Next tier is the default")
	setup._validate("RAT")
	_check(setup.opening.text == "TEA", "Earlier challenges draw from same-length mastery")
	setup.passive.select(1)
	_enter_seed(app, "RAT")
	run = app.session
	_check(run.rack.begins_with("TEA") and run.level.seed_word == "RAT" and run.buff == "Workshop",
		"Challenge and opening are independent")
	run.ink = 10
	_check(run.swap_letter(0, "A") and run.buy_perk(run.perk_offers()[0]), "Shop works with persistent loadouts")
	var copy := Session.from_build_snapshot(run.build_snapshot(), app.corpus)
	_check(copy.config.opening == "TEA" and copy.buff == "Workshop" and copy.perks == run.perks
		and copy.restart().perks.is_empty() and copy.restart().rack.begins_with("TEA"), "Restart retains opening but clears purchases")
	for wave in 3:
		app.campaign.wave_button.pressed.emit()
		run.combat._spawn_remaining = 0
		run.step()
	_check(app.lifecycle.changes.previous_level == app.lifecycle.changes.level and app.lifecycle.changes.mastered == ["RAT"], "Earlier victories master without leveling")
	_press(app, "Next Challenge")
	_check(app.seed_selection.passive.text == "Workshop", "Last passive remains selected")
	app.free()

func _check_completion_sheet() -> void:
	var result := {"result": "won", "seed": "SPURRING", "cleared": 8, "length": 8,
		"core": 10, "initial": 10, "score": 11, "towers": 4}
	var rewards := Progression.Changes.new()
	rewards.previous_level = 6
	rewards.level = 7
	rewards.limit = 9
	rewards.mastered.append("SPURRING")
	for first in [true, false]:
		var sheet := CenterContainer.new()
		root.add_child(sheet)
		Main.Completion.populate(sheet, result, PackedStringArray(["FIRE", "STORM"]),
			quit, quit, quit, rewards)
		var labels := PackedStringArray()
		for label: Label in sheet.find_children("*", "Label", true, false):
			labels.append(label.text)
		_check(labels.count("SPURRING") == 1 and labels.has("MASTERED") == first
			and labels.has("LEVEL VI → VII") == first, "Only first mastery announces rewards")
		var toggle: Button
		for button: Button in sheet.find_children("*", "Button", true, false):
			if button.text.begins_with("+2 discoveries"):
				toggle = button
		_check(toggle != null, "Discovery count is interactive")
		if toggle:
			var list := toggle.get_parent().get_child(toggle.get_index() + 1)
			_check(not list.visible, "Discoveries start collapsed")
			toggle.button_pressed = true
			_check(list.visible and list.get_child(0).text == "FIRE\nSTORM", "Disclosure reveals discoveries")
			toggle.button_pressed = false
			_check(not list.visible, "Disclosure closes")
		sheet.free()
		rewards = Progression.Changes.new()


func _check_library() -> void:
	var app := MAIN_SCENE.instantiate() as Main
	app.corpus = Fixture.local_corpus(Fixture.WORDS)
	root.add_child(app)
	_press(app, "Archives")
	var rack_choice := app._overlay.find_children("*", "Button", true, false).filter(
		func(button: Button) -> bool: return button.text == "+1 rack capacity")[0] as Button
	rack_choice.button_pressed = true
	rack_choice.pressed.emit()
	_check(app.profile.library == {"0": "rack"}, "Archives equips the chosen upgrade")
	rack_choice.button_pressed = false
	rack_choice.pressed.emit()
	_check(app.profile.library.is_empty(), "Clicking an equipped choice clears it")
	app.profile.library = {"0": "rack", "3": "damage", "5": "relocate", "8": "conduct"}
	_escape(app)
	_press(app, "New Run")
	_enter_seed(app, "RAT")
	var run := app.session
	_check(run != null and run.rack.length() == 11 and run.has_upgrade("conduct"),
		"New Run applies the rack upgrade and freezes the Library choices")
	var positions: Array[Vector2i] = []
	for y in run.level.size.y:
		for x in run.level.size.x:
			var cell := Vector2i(x, y)
			if run.buildable(cell):
				positions.append(cell)
	_check(run.place("RAT", positions[0]).is_empty(), "The starting word places a tower")
	var tower := run.tower_at(positions[0])
	_check(run.relocate(tower, positions[1]) and run.tower_at(positions[0]) == null
		and run.tower_at(positions[1]) == tower and not run.relocate(tower, positions[2]),
		"Relocation moves a tower and spends the one campaign use")
	var baseline := Session.new(run.level, app.corpus, false,
		CampaignConfig.restore(app.corpus, "RAT", "RAT", run.buff, run.level.balance, "campaign"))
	var original := baseline.preview_base(baseline.definition_for("RAT")).behaviors[0].parameters.damage
	var upgraded := run.preview_base(run.definition_for("RAT")).behaviors[0].parameters.damage
	_check(is_equal_approx(upgraded, original * 1.1), "Workshop damage reaches the tower configuration")
	var route := run.level.route_at(0)
	var wet := Fixture.spawn_enemy(run.combat, route, 0.1)
	var dry := Fixture.spawn_enemy(run.combat, route, 0.2)
	var lightning := GameplayBehavior.new()
	lightning.element = "lightning"
	lightning.affinity = 1
	EffectResolution._mark(wet, "water", 1, 10, tower)
	EffectResolution._elemental(run.combat, wet, lightning, 10, tower)
	_check(dry.hp < dry.max_hp, "Laboratory Conduct reaches a nearby dry enemy")
	app.profile.library.clear()
	var restored := Session.from_build_snapshot(run.build_snapshot(), app.corpus)
	_check(restored != null and restored.has_upgrade("damage") and not restored.can_relocate()
		and restored.tower_at(positions[1]) != null and restored.restart().can_relocate(),
		"Checkpoint freezes the loadout and spent relocation, while restart refreshes the use")
	var daily := CampaignConfig.restore(app.corpus, "RAT", "RAT", CampaignConfig.STANDARD,
		CampaignBalance.new(), "practice", {"0": "rack"})
	_check(daily == null, "Daily practice rejects a Library loadout")
	app.free()
