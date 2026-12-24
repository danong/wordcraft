extends Control

const Session := preload("res://src/session.gd")
const Completion := preload("res://src/campaign_completion.gd")
const CampaignView := preload("res://src/campaign_view.gd")
const LevelGenerator := preload("res://src/level_generator.gd")
const SettingsScreen := preload("res://src/settings_screen.gd")
const SeedSelection := preload("res://src/seed_selection.gd")
const UI := preload("res://src/ui_theme.gd")
const LibraryHub := preload("res://src/library_hub.gd")

const Tutorial := preload("res://src/tutorial_campaign.gd")

enum Screen { MENU, SEED, CAMPAIGN, PAUSE, SETTINGS, COMPLETION, DICTIONARY, STATISTICS, DAILY, ROOM }

var corpus: PlayableCorpus
var persistence: WordcraftPersistence
var profile := PlayerProfile.new()
var attempt: CampaignAttempt
var _saved_attempt: CampaignAttempt
var settings := ApplicationSettings.new()
var _balance := CampaignBalance.new()
var _developer := false
var session: Session
var campaign: CampaignView
var screen := Screen.MENU
var seed_selection: SeedSelection
var dictionary_screen: DictionaryScreen
var settings_screen: SettingsScreen
var continue_button: Button
var dialog: ConfirmationDialog

var _daily_date := ""
var _official_start_failed := false
var _confirming_official := false
var _saved_run: Session
var _storage_notice: Label
var _overlay: Control
var _settings_parent: Screen
var _previous_speed: ApplicationSettings.Speed
var _storage_failure_callback: JavaScriptObject
var lifecycle: CampaignLifecycle
var _confirmation_focus: Control

var _room := 0
var _room_narrow := false

var _stock: Texture2D

func _draw() -> void:
	# The clear color matches the ground. Avoid drawing grain under opaque play sheets.
	if screen in [Screen.MENU, Screen.CAMPAIGN, Screen.PAUSE, Screen.COMPLETION]:
		return
	draw_texture_rect(_stock, Rect2(Vector2.ZERO, size), true)

func _fit_phone() -> void:
	var window := get_window()
	var portrait := window.size.y >= window.size.x
	var minimum := Vector2i(560, 860) if portrait else Vector2i(960, 630)
	if window.content_scale_size != minimum:
		window.content_scale_size = minimum

func _ready() -> void:
	UI.phone = OS.has_feature("web") and JavaScriptBridge.eval("matchMedia('(pointer: coarse)').matches")
	if UI.phone:
		_fit_phone()
		get_window().size_changed.connect(_fit_phone)
	var grain := Image.create(128, 128, false, Image.FORMAT_RGB8)
	var noise := RandomNumberGenerator.new()
	noise.seed = 1824
	for y in 128:
		for x in 128:
			grain.set_pixel(x, y, UI.BG.lerp(UI.INK, noise.randf_range(-0.025, 0.025)))
	_stock = ImageTexture.create_from_image(grain)
	theme = UI.create()
	resized.connect(_resize_room)
	if corpus == null:
		corpus = session.corpus if session != null else PlayableCorpus.new()
	if session != null:
		persistence = null
		_open_campaign(session)
		return
	for option in OS.get_cmdline_user_args():
		if option.begins_with("--balance="):
			_balance = CampaignBalance.parse(option.trim_prefix("--balance="))
			if _balance == null or not Array(OS.get_cmdline_user_args()).any(func(arg: String) -> bool:
					return arg == "--authored" or arg.begins_with("--seed-word=")):
				push_error("Invalid balance or missing --seed-word=WORD / --authored")
				get_tree().quit(1)
				return
	for argument: String in OS.get_cmdline_user_args():
		if argument == "--authored":
			_developer = true
			persistence = null
			var level := Session.DefaultLevel.create(_balance)
			_open_campaign(Session.new(level, corpus, true, CampaignConfig.authored(level, CampaignConfig.STANDARD)))
			return
		if argument.begins_with("--seed-word="):
			_developer = true
			persistence = null
			var word := corpus.seed_word(argument.trim_prefix("--seed-word="))
			var setup := CampaignConfig.create(corpus, word, word, CampaignConfig.STANDARD, _balance, "developer")
			if setup == null:
				push_error("Invalid seed word")
				get_tree().quit(1)
				return
			_start(setup)
			return
	if persistence == null and DisplayServer.get_name() != "headless":
		persistence = WordcraftPersistence.new()
	if persistence != null:
		persistence.load_settings(settings)
		persistence.load_profile(profile)
		_saved_run = persistence.load_campaign(corpus, profile)
		_saved_attempt = persistence.loaded_attempt
		_create_storage_notice()
	_show_menu()

func _create_storage_notice() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	_storage_notice = UI.label("", 14, UI.INK)
	layer.add_child(_storage_notice)
	_storage_notice.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_storage_notice.offset_top = -55
	_storage_notice.offset_bottom = -8
	_storage_notice.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_storage_notice.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	_storage_notice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_storage_notice.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_storage_notice.add_theme_color_override("font_outline_color", UI.BG)
	_storage_notice.add_theme_constant_override("outline_size", 6)
	if OS.has_feature("web"):
		_storage_failure_callback = JavaScriptBridge.create_callback(_browser_storage_failed)
		JavaScriptBridge.get_interface("window").addEventListener("wordcraft-storage-failed", _storage_failure_callback)
	persistence.feedback_changed.connect(_update_storage_notice)
	_update_storage_notice()

func _browser_storage_failed(_arguments: Array) -> void:
	persistence.browser_sync_failed()

func _update_storage_notice() -> void:
	var messages := PackedStringArray()
	for message: String in [persistence.campaign_feedback, persistence.settings_feedback, persistence.profile_feedback, persistence.browser_feedback]:
		if not message.is_empty():
			messages.append(message)
	_storage_notice.text = "\n".join(messages)
	_storage_notice.visible = not messages.is_empty()

func _exit_tree() -> void:
	if _storage_failure_callback != null:
		JavaScriptBridge.get_interface("window").removeEventListener("wordcraft-storage-failed", _storage_failure_callback)
		_storage_failure_callback = null
	# A retained campaign can be outside the tree while the application exits.
	if is_instance_valid(campaign) and campaign.get_parent() == null:
		campaign.free()


func _input(event: InputEvent) -> void:
	if _confirming_official or not event.is_action_pressed("pause"):
		return
	if is_instance_valid(dialog) and dialog.visible:
		_cancel_confirmation()
		get_viewport().set_input_as_handled()
		return
	if screen == Screen.SEED and seed_selection.popup_visible():
		return
	if screen == Screen.DICTIONARY and dictionary_screen.popup_visible():
		return
	if screen == Screen.SETTINGS and settings_screen.speed.get_popup().visible:
		# The embedded popup handles its own cancel before returning focus.
		return
	get_viewport().set_input_as_handled()
	match screen:
		Screen.DICTIONARY:
			_show_room(0, true)
		Screen.ROOM:
			_show_menu(_room)
		Screen.SEED, Screen.COMPLETION, Screen.STATISTICS, Screen.DAILY:
			_show_menu()
		Screen.SETTINGS:
			_close_settings()
		Screen.CAMPAIGN:
			if not campaign.clear_escape_context():
				_show_pause()
		Screen.PAUSE:
			_resume()

func _transition(destination: Screen) -> void:
	if _overlay != null:
		remove_child(_overlay)
		_overlay.queue_free()
		_overlay = null
	seed_selection = null
	settings_screen = null
	dictionary_screen = null
	continue_button = null
	screen = destination
	queue_redraw()
	if campaign == null:
		return
	var show_board := screen in [Screen.CAMPAIGN, Screen.PAUSE, Screen.COMPLETION]
	campaign.set_interactive(false)
	if show_board and campaign.get_parent() == null:
		add_child(campaign)
	elif not show_board and campaign.get_parent() == self:
		remove_child(campaign)
	if show_board:
		var focus := get_viewport().gui_get_focus_owner()
		if focus != null and campaign.is_ancestor_of(focus):
			focus.release_focus()
		campaign.set_interactive(screen == Screen.CAMPAIGN)

func _mount(content: CenterContainer, dim := false) -> void:
	_overlay = Control.new()
	add_child(_overlay)
	_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if dim:
		var shade := ColorRect.new()
		shade.color = Color(0.12, 0.15, 0.16, 0.48)
		_overlay.add_child(shade)
		shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_overlay.add_child(content)
	content.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

func _show_menu(focus_room := -1) -> void:
	_transition(Screen.MENU)
	if session != null and not _resumable():
		_discard_campaign()
	var hub := LibraryHub.new()
	_overlay = hub
	add_child(hub)
	hub.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hub.setup(_show_room)
	hub.command(hub.header, "Settings", _show_settings)
	hub.command(hub.header, "Profile", _show_statistics)
	if not OS.has_feature("web"):
		hub.command(hub.header, "Quit", get_tree().quit)

	var resumable := _resumable() or _saved_run != null
	var new_run := hub.command(hub.actions, "New Run", _new_run, not resumable)
	continue_button = hub.command(hub.actions, "Continue", _resume, resumable)
	continue_button.disabled = not resumable
	continue_button.visible = resumable
	continue_button.focus_mode = Control.FOCUS_ALL if resumable else Control.FOCUS_NONE
	var daily := hub.command(hub.actions, "Daily", _show_daily)
	daily.custom_minimum_size.x = 102
	if resumable:
		new_run.custom_minimum_size.x = 102
	else:
		var spacer := Control.new()
		spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
		spacer.custom_minimum_size.x = daily.custom_minimum_size.x
		hub.actions.add_child(spacer)
		hub.actions.move_child(spacer, 0)

	if profile.tutorial_choice.is_empty() and persistence != null:
		var message := UI.label("New to Wordcraft? I can show you the ropes.", 18, LibraryHub.IVORY)
		message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		message.add_theme_color_override("font_outline_color", LibraryHub.SHADOW)
		message.add_theme_constant_override("outline_size", 7)
		hub.welcome.add_child(message)
		var options := HBoxContainer.new()
		options.alignment = BoxContainer.ALIGNMENT_CENTER
		hub.welcome.add_child(options)
		var play := hub.command(options, "Play tutorial", _play_tutorial)
		hub.command(options, "Skip", func() -> void:
			_save_tutorial_choice("skip")
			_show_menu())
		play.grab_focus()
	elif focus_room >= 0:
		hub.rooms[focus_room].grab_focus()
	elif resumable:
		continue_button.grab_focus()
	else:
		new_run.grab_focus()
	print("WORDCRAFT_MENU")

func _resize_room() -> void:
	if screen == Screen.ROOM and _room_narrow != (size.x < 800):
		_show_room(_room)

func _show_room(index: int, collection_focus := false) -> void:
	_transition(Screen.ROOM)
	_room = index
	var center := CenterContainer.new()
	_mount(center)
	var sheet := PanelContainer.new()
	center.add_child(sheet)
	var paper := UI.style(UI.SURFACE, UI.LINE)
	paper.set_content_margin_all(18)
	sheet.add_theme_stylebox_override("panel", paper)
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 8)
	sheet.add_child(content)
	var back := UI.command_button(content, "‹ Library", _show_menu.bind(index))
	content.add_child(UI.label(LibraryUpgrades.ROOMS[index], 30))
	_room_narrow = size.x < 800
	for tier in 3:
		content.add_child(UI.label("Tier " + UI.ROMAN[tier + 1], 16))
		var row: BoxContainer = VBoxContainer.new() if _room_narrow else HBoxContainer.new()
		content.add_child(row)
		var slot := str(index * 3 + tier)
		var group := ButtonGroup.new()
		group.allow_unpress = true
		var choices: Dictionary = LibraryUpgrades.TIERS[index][tier]
		for id: String in choices:
			var choice := UI.button(row, choices[id], Callable())
			choice.toggle_mode = true
			choice.button_group = group
			choice.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			choice.custom_minimum_size.y = 45 if _room_narrow else 42
			choice.add_theme_stylebox_override("normal", UI.style(Color.TRANSPARENT, UI.LINE))
			choice.add_theme_stylebox_override("pressed", UI.style(UI.WASH, UI.ACCENT))
			choice.set_pressed_no_signal(profile.library.get(slot) == id)
			choice.pressed.connect(_choose_upgrade.bind(choice, slot, id))
	back.grab_focus()
	if index == 0:
		var collection := UI.command_button(content, "Collection", _show_dictionary)
		if collection_focus:
			collection.grab_focus()

func _choose_upgrade(choice: Button, slot: String, id: String) -> void:
	if choice.button_pressed:
		profile.library[slot] = id
	else:
		profile.library.erase(slot)
	if persistence != null:
		persistence.retry_profile(profile, true)

func _save_tutorial_choice(choice: String) -> void:
	profile.tutorial_choice = choice
	if persistence != null:
		persistence.retry_profile(profile, true)

func _play_tutorial() -> void:
	_save_tutorial_choice("play")
	_show_seed(Tutorial.SEED, true)

func _new_run() -> void:
	_show_seed()

func _show_seed(previous := "", tutorial := false) -> void:
	_transition(Screen.SEED)
	seed_selection = SeedSelection.new()
	_mount(seed_selection)
	seed_selection.seed_chosen.connect(_choose_seed.bind(tutorial))
	seed_selection.back_requested.connect(_show_menu)
	var active := _active_attempt()
	var warning := ""
	if active != null:
		warning = _replacement_message() if active.is_official() else "Starting replaces your run."
	seed_selection.setup(corpus, profile, previous, warning,
		_balance if _developer else null, tutorial)
	print("WORDCRAFT_SEED_SELECTION")

func _choose_seed(raw: String, tutorial := false) -> void:
	if screen != Screen.SEED:
		return
	if tutorial:
		_start(CampaignConfig.create(corpus, Tutorial.SEED, Tutorial.SEED, CampaignConfig.STANDARD,
			CampaignBalance.new(), "tutorial"))
		return
	var word := corpus.seed_word(raw)
	var config := CampaignConfig.create(corpus, word, seed_selection.opening.text,
		seed_selection.passive.text, _balance, "developer" if _developer else "campaign", Progression.new(profile, corpus), {} if _developer else profile.library)
	if config == null:
		seed_selection.show_error("Choose an unlocked challenge and loadout.")
		return
	_start(config)

func _start(config: CampaignConfig, context: CampaignAttempt = null) -> void:
	if config == null:
		return
	if config.mode == "tutorial":
		_begin_campaign(Session.new(Tutorial.level(config.balance), corpus, true, config))
		return
	var generated := LevelGenerator.generate(config.challenge, config.balance)
	if generated == null:
		return
	_begin_campaign(Session.new(generated.level, corpus, true, config), context)

func _discard_campaign() -> void:
	lifecycle = null
	if campaign != null:
		campaign.set_interactive(false)
		if campaign.get_parent() == self:
			remove_child(campaign)
		campaign.queue_free()
		campaign = null
	session = null

func _begin_campaign(run: Session, context: CampaignAttempt = null) -> void:
	if _confirming_official or not run.can_build():
		return
	var identity := context if context != null else CampaignAttempt.new()
	if persistence != null:
		var replacing := _active_attempt() != null
		if not persistence.stage_campaign(profile, run, identity, replacing):
			if identity.is_official():
				_official_start_failed = true
				_show_daily()
			return
	elif identity.is_official():
		return
	if identity.is_official():
		_discard_campaign()
		_saved_run = run
		_saved_attempt = identity
		_resume(false)
		return
	_saved_run = null
	_saved_attempt = null
	if run.config != null and run.config.mode == "campaign":
		profile.openings[str(run.config.opening.length())] = run.config.opening
		profile.passive = run.config.passive
		if persistence != null:
			persistence.retry_profile(profile, true)
	_open_campaign(run, identity)

func _open_campaign(run: Session, context: CampaignAttempt = null) -> void:
	_discard_campaign()
	attempt = context if context != null else CampaignAttempt.new()
	session = run
	lifecycle = CampaignLifecycle.new(run, attempt, profile, persistence)
	lifecycle.completed.connect(_show_completion)
	campaign = CampaignView.new()
	campaign.session = session
	campaign.knowledge = WordKnowledge.new(profile)
	campaign.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	campaign.pause_requested.connect(_show_pause)
	_transition(Screen.CAMPAIGN)
	campaign.apply_settings(settings)
	if not session.combat.outcome.is_empty():
		_show_completion()

func _resumable() -> bool:
	return session != null and session.combat.outcome.is_empty()

func _resume(restoring := true) -> void:
	if _confirming_official:
		return
	if _saved_run != null:
		if _saved_attempt.is_official():
			if not persistence.register_official(profile, _saved_attempt):
				_show_daily()
				return
			_confirming_official = true
			_show_daily()
			var confirmed := await persistence.confirm_official(_saved_attempt)
			_confirming_official = false
			if not confirmed:
				_show_daily()
				return
		var restored := _saved_run
		_saved_run = null
		_open_campaign(restored, _saved_attempt)
		_saved_attempt = null
		if restoring:
			print("WORDCRAFT_RESTORED WAVE ", restored.combat.wave, " TOWERS ", restored.towers.size(),
				" RACK ", restored.rack, " INK ", restored.ink)
	elif _resumable():
		_transition(Screen.CAMPAIGN)
		print("WORDCRAFT_RESUMED")

func _show_pause() -> void:
	if screen != Screen.CAMPAIGN or not _resumable():
		return
	_show_pause_screen()

func _show_pause_screen() -> void:
	_transition(Screen.PAUSE)
	var content := CenterContainer.new()
	_mount(content, true)
	var menu := UI.menu_panel(content, "PAUSED", 232)
	menu.add_theme_constant_override("separation", 18)
	(menu.get_child(0) as Label).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UI.button(menu, "Resume", _resume).grab_focus()
	UI.button(menu, "Settings", _show_settings)
	UI.button(menu, "Restart run", _restart)
	UI.button(menu, "Main menu", _show_menu)
	print("WORDCRAFT_PAUSED")

func _show_settings() -> void:
	_settings_parent = screen
	_previous_speed = settings.speed
	_transition(Screen.SETTINGS)
	settings_screen = SettingsScreen.new()
	_mount(settings_screen)
	settings_screen.back_requested.connect(_close_settings)
	if persistence != null:
		settings_screen.changed.connect(persistence.save_settings.bind(settings))
	var reset := _confirm_profile_reset.bind(true) if persistence != null else Callable()
	settings_screen.setup(settings, reset,
		_play_tutorial if _settings_parent == Screen.MENU else Callable())
	print("WORDCRAFT_SETTINGS ", settings.speed)

func _close_settings() -> void:
	if _resumable() and _previous_speed != settings.speed:
		campaign.apply_settings(settings)
	if _settings_parent == Screen.PAUSE:
		# Rebuild the overlay while keeping simulation suspended.
		_show_pause_screen()
	else:
		_show_menu()

func _show_completion() -> void:
	_transition(Screen.COMPLETION)
	print("WORDCRAFT_COMPLETION ", session.combat.outcome)
	var content := CenterContainer.new()
	_mount(content, true)
	var result: Dictionary = profile.campaigns.get(attempt.id, attempt.complete(session))
	Completion.populate(content, result, profile.discovered_in(attempt.id),
		_restart, _new_run, _show_menu, lifecycle.changes)

func _restart() -> void:
	var action := func() -> void:
		var previous := attempt
		_begin_campaign(session.restart(), attempt.practice())
		if previous != attempt:
			print("WORDCRAFT_RESTARTED")
	if _resumable() and attempt.is_official():
		_confirm("Restart as practice?", _replacement_message(), "Restart as practice", action)
	else:
		_confirm_replacement("Restart this run?", "Restart run", action)

func _confirm_replacement(title: String, caption: String, action: Callable) -> void:
	if not _resumable() and _saved_run == null:
		action.call()
		return
	_confirm(title, _replacement_message(), caption, action)

func _confirm(title: String, message: String, caption: String, action: Callable) -> void:
	_confirmation_focus = get_viewport().gui_get_focus_owner()
	dialog = ConfirmationDialog.new()
	dialog.title = title
	dialog.dialog_text = message
	dialog.ok_button_text = caption
	dialog.unresizable = true
	dialog.transient = true
	dialog.exclusive = true
	dialog.confirmed.connect(func() -> void:
		_cancel_confirmation()
		action.call()
	)
	dialog.canceled.connect(_cancel_confirmation)
	add_child(dialog)
	dialog.popup_centered(Vector2i(360, 108))
	dialog.get_cancel_button().grab_focus.call_deferred()

func _cancel_confirmation() -> void:
	if dialog == null:
		return
	var closed := dialog
	dialog = null
	closed.hide()
	closed.queue_free()
	if is_instance_valid(_confirmation_focus):
		_confirmation_focus.grab_focus()
	_confirmation_focus = null


func _show_dictionary() -> void:
	_transition(Screen.DICTIONARY)
	dictionary_screen = DictionaryScreen.new()
	_mount(dictionary_screen)
	dictionary_screen.populate(profile, corpus, _show_room.bind(0, true))
	print("WORDCRAFT_DICTIONARY ", profile.discoveries.size())

func _show_statistics() -> void:
	_transition(Screen.STATISTICS)
	var content := StatisticsScreen.new()
	_mount(content)
	var reset := Callable()
	if persistence != null and persistence.profile_locked:
		reset = _confirm_profile_reset
	content.populate(profile, _show_menu, reset)
	print("WORDCRAFT_STATISTICS ", profile.campaigns.size())

func _confirm_profile_reset(fresh_start := false) -> void:
	var message := "Delete saved discoveries and history?"
	if fresh_start:
		message = "Delete your profile, campaign history, and current run?"
	_confirm("Reset player profile?", message, "Reset profile", func() -> void:
		if not persistence.reset_profile(profile, fresh_start):
			return
		if fresh_start:
			_discard_campaign()
			_saved_run = null
			_saved_attempt = null
			attempt = null
			_show_menu()
		else:
			persistence.retry_profile(profile)
			_show_statistics()
	)

func _active_attempt() -> CampaignAttempt:
	return _saved_attempt if _saved_run != null else (attempt if _resumable() else null)

func _replacement_message() -> String:
	var previous := _active_attempt()
	if previous != null and previous.is_official():
		return "Progress will be lost. The official attempt for %s UTC cannot be replayed." % previous.daily.date
	return "Progress in this campaign will be lost."

func _process(_delta: float) -> void:
	if screen == Screen.DAILY and not _confirming_official and _daily_date != DailyChallenge.utc_date() and dialog == null:
		_show_daily()

func _show_daily() -> void:
	_transition(Screen.DAILY)
	_daily_date = DailyChallenge.utc_date()
	var content := DailyScreen.new()
	_mount(content)
	content.populate(DailyChallenge.new(_daily_date), profile, _active_attempt(),
		not _official_start_failed and persistence != null and persistence.can_register_official(),
		_choose_daily, _resume, _show_menu, _confirming_official)

func _choose_daily(challenge: DailyChallenge, official: bool) -> void:
	var begin := func() -> void:
		if challenge.date != DailyChallenge.utc_date():
			_show_daily()
			return
		if official and (_official_start_failed or persistence == null or not persistence.can_register_official()
			or not profile.official_id(challenge.date).is_empty()):
			_show_daily()
			return
		var context := CampaignAttempt.new()
		context.daily = {"date": challenge.date, "ruleset": DailyChallenge.RULESET, "official": official}
		_start(CampaignConfig.create(corpus, challenge.seed, challenge.seed, CampaignConfig.STANDARD,
			CampaignBalance.new(), CampaignAttempt.mode_for(context.daily)), context)
	if official:
		var message := "Starting uses your one official attempt for %s UTC. You can resume from the menu." % challenge.date
		if _active_attempt() != null:
			message += "\n" + _replacement_message()
		_confirm("Start official attempt?", message, "Start official attempt", begin)
	else:
		_confirm_replacement("Start practice?", "Start practice", begin)
