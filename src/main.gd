extends Control

const Session := preload("res://src/session.gd")
const Completion := preload("res://src/campaign_completion.gd")
const CampaignView := preload("res://src/campaign_view.gd")
const LevelGenerator := preload("res://src/level_generator.gd")
const SettingsScreen := preload("res://src/settings_screen.gd")
const SeedSelection := preload("res://src/seed_selection.gd")
const UI := preload("res://src/ui_theme.gd")
const WordRules := preload("res://src/word_rules.gd")

enum Screen { MENU, SEED, CAMPAIGN, PAUSE, SETTINGS, COMPLETION, DICTIONARY, STATISTICS, DAILY, BUFF }

var corpus: PlayableCorpus
var persistence: WordcraftPersistence
var profile := PlayerProfile.new()
var attempt: CampaignAttempt
var _saved_attempt: CampaignAttempt
var settings := ApplicationSettings.new()
var _balance := CampaignBalance.new()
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
var _visibility_callback: JavaScriptObject
var _blur_callback: JavaScriptObject
var _storage_failure_callback: JavaScriptObject
var _confirmation_focus: Control

func _ready() -> void:
	theme = UI.create()
	if corpus == null:
		corpus = session.corpus if session != null else PlayableCorpus.new()
	_watch_visibility()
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
			persistence = null
			_offer_buff(Session.new(Session.DefaultLevel.create(_balance), corpus))
			return
		if argument.begins_with("--seed-word="):
			persistence = null
			var raw := argument.trim_prefix("--seed-word=")
			_show_seed(raw)
			_choose_seed(raw)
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
	_storage_notice.add_theme_color_override("font_outline_color", Color.BLACK)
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
	if _visibility_callback != null:
		JavaScriptBridge.get_interface("document").removeEventListener("visibilitychange", _visibility_callback)
		_visibility_callback = null
	if _blur_callback != null:
		JavaScriptBridge.get_interface("window").removeEventListener("blur", _blur_callback)
		_blur_callback = null
	# A retained campaign can be outside the tree while the application exits.
	if is_instance_valid(campaign) and campaign.get_parent() == null:
		campaign.free()

func _watch_visibility() -> void:
	if not OS.has_feature("web"):
		return
	_visibility_callback = JavaScriptBridge.create_callback(_visibility_changed)
	JavaScriptBridge.get_interface("document").addEventListener("visibilitychange", _visibility_callback)
	_blur_callback = JavaScriptBridge.create_callback(_browser_blurred)
	JavaScriptBridge.get_interface("window").addEventListener("blur", _blur_callback)

func _browser_blurred(_arguments: Array) -> void:
	_pause_active_combat()

func _visibility_changed(_arguments: Array) -> void:
	if JavaScriptBridge.get_interface("document").hidden:
		_pause_active_combat()

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_pause_active_combat()

func _pause_active_combat() -> void:
	if screen == Screen.CAMPAIGN and session != null and session.combat.active:
		_show_pause()

func _input(event: InputEvent) -> void:
	if _confirming_official or not event.is_action_pressed("pause"):
		return
	if is_instance_valid(dialog) and dialog.visible:
		_cancel_confirmation()
		get_viewport().set_input_as_handled()
		return
	if screen == Screen.DICTIONARY and dictionary_screen.popup_visible():
		return
	if screen == Screen.SETTINGS and settings_screen.speed.get_popup().visible:
		# The embedded popup handles its own cancel before returning focus.
		return
	get_viewport().set_input_as_handled()
	match screen:
		Screen.SEED, Screen.COMPLETION, Screen.DICTIONARY, Screen.STATISTICS, Screen.DAILY:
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
		shade.color = Color(0.04, 0.07, 0.08, 0.74)
		_overlay.add_child(shade)
		shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_overlay.add_child(content)
	content.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

func _show_menu() -> void:
	_transition(Screen.MENU)
	if session != null and not _resumable():
		_discard_campaign()
	var content := CenterContainer.new()
	_mount(content)
	var layout := VBoxContainer.new()
	layout.add_theme_constant_override("separation", 0)
	content.add_child(layout)
	var wordmark := HBoxContainer.new()
	wordmark.alignment = BoxContainer.ALIGNMENT_CENTER
	wordmark.add_theme_constant_override("separation", 25)
	layout.add_child(wordmark)
	for letter: String in "wordcraft":
		var glyph := HBoxContainer.new()
		glyph.add_theme_constant_override("separation", 0)
		wordmark.add_child(glyph)
		glyph.add_child(UI.label(letter, 72))
		var points := UI.label(str(WordRules.POINTS[letter.to_upper()]), 20, UI.MUTED)
		points.size_flags_vertical = Control.SIZE_SHRINK_END
		glyph.add_child(points)
	var wordmark_gap := Control.new()
	wordmark_gap.custom_minimum_size.y = 48
	layout.add_child(wordmark_gap)

	var menu := VBoxContainer.new()
	menu.custom_minimum_size.x = 340
	menu.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	menu.add_theme_constant_override("separation", 12)
	layout.add_child(menu)
	var new_run := UI.command_button(menu, "New Run", _show_seed, true)
	continue_button = UI.command_button(menu, "Continue", _resume)
	continue_button.disabled = not _resumable() and _saved_run == null
	continue_button.focus_mode = Control.FOCUS_NONE if continue_button.disabled else Control.FOCUS_ALL
	if continue_button.disabled:
		continue_button.mouse_default_cursor_shape = Control.CURSOR_ARROW
	UI.command_button(menu, "Daily Challenge", _show_daily)
	var divider := HSeparator.new()
	divider.custom_minimum_size.y = 34
	menu.add_child(divider)
	UI.command_button(menu, "Dictionary", _show_dictionary)
	UI.command_button(menu, "Statistics", _show_statistics)
	UI.command_button(menu, "Settings", _show_settings)
	if continue_button.disabled:
		new_run.grab_focus()
	else:
		continue_button.grab_focus()
	print("WORDCRAFT_MENU")

func _show_seed(previous := "") -> void:
	_transition(Screen.SEED)
	seed_selection = SeedSelection.new()
	_mount(seed_selection)
	seed_selection.seed_chosen.connect(_choose_seed)
	seed_selection.back_requested.connect(_show_menu)
	seed_selection.setup(corpus, previous)
	print("WORDCRAFT_SEED_SELECTION")

func _choose_seed(raw: String) -> void:
	if screen != Screen.SEED or (is_instance_valid(dialog) and dialog.visible):
		return
	var word := corpus.seed_word(raw)
	if word.is_empty():
		seed_selection.show_error("Seed must be a playable word of 3–10 letters.")
		return
	var generated := LevelGenerator.generate(word, _balance)
	if generated == null:
		seed_selection.show_error("Level generation failed.")
		return
	_confirm_replacement("Start a new run?", "New run", func() -> void:
		_begin_campaign(Session.new(generated.level, corpus))
	)

func _discard_campaign() -> void:
	if session != null and session.finished.is_connected(_complete_campaign):
		session.finished.disconnect(_complete_campaign)
		session.checkpoint_requested.disconnect(_checkpoint_campaign)
		session.words_committed.disconnect(_record_words)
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
	_offer_buff(run, identity)

func _offer_buff(run: Session, context: CampaignAttempt = null) -> void:
	if not run.level.balance.wordplay or not run.buff.is_empty() or run.combat.wave or not run.towers.is_empty():
		_open_campaign(run, context)
		return
	_discard_campaign()
	_transition(Screen.BUFF)
	var content := CenterContainer.new()
	_mount(content)
	var panel := UI.menu_panel(content, "Choose a buff", 460)
	panel.add_child(UI.label("%s  /  %d waves" % [run.level.seed_word, run.level.wave_count], 16, UI.WORD))
	var offers := run.offers()
	for id in offers:
		var button := UI.command_button(panel, "%s   ·   %s" % [id.rpad(10), Session.Passives.BUFFS[id][0]], func() -> void:
			if run.choose_buff(id):
				_open_campaign(run, context)
				_checkpoint_campaign()
		)
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		if id == offers[0]:
			button.grab_focus()
	print("WORDCRAFT_BUFF")

func _checkpoint_campaign() -> void:
	if persistence != null:
		persistence.retry_profile(profile)
		persistence.save_campaign(session, attempt)

func _complete_campaign() -> void:
	_saved_run = null
	if persistence != null:
		persistence.record_completion(profile, attempt, attempt.complete(session))
	elif not profile.campaigns.has(attempt.id):
		profile.campaigns[attempt.id] = attempt.complete(session)
	_show_completion()

func _open_campaign(run: Session, context: CampaignAttempt = null) -> void:
	_discard_campaign()
	attempt = context if context != null else CampaignAttempt.new()
	session = run
	campaign = CampaignView.new()
	campaign.session = session
	campaign.knowledge = WordKnowledge.new(profile)
	campaign.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	campaign.pause_requested.connect(_show_pause)
	session.finished.connect(_complete_campaign)
	session.checkpoint_requested.connect(_checkpoint_campaign)
	session.words_committed.connect(_record_words)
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
		_offer_buff(restored, _saved_attempt)
		_saved_attempt = null
		if restoring:
			print("WORDCRAFT_RESTORED WAVE ", restored.combat.wave, " TOWERS ", restored.towers.size(),
				" RACK ", restored.rack, " COINS ", restored.coins)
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
	var menu := UI.menu_panel(content, "PAUSED")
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
	settings_screen.setup(settings)
	print("WORDCRAFT_SETTINGS ", settings.speed, " MOTION ", settings.reduced_motion)

func _close_settings() -> void:
	if _resumable():
		campaign.apply_settings(settings, _previous_speed != settings.speed)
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
		_restart, _show_seed.bind(session.level.seed_word), _show_menu)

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


func _record_words(tower: String, upgrade: String, board: PackedStringArray) -> void:
	var changed := false
	var timestamp := PlayerProfile.now()
	if not tower.is_empty():
		changed = profile.discover(tower, "tower", attempt.id, timestamp)
		changed = profile.discover(tower, "upgrade", attempt.id, timestamp) or changed
	if not upgrade.is_empty():
		changed = profile.discover(upgrade, "upgrade", attempt.id, timestamp) or changed
	for word: String in board:
		changed = profile.discover(word, "board", attempt.id, timestamp) or changed
	if persistence != null:
		persistence.retry_profile(profile, changed)

func _show_dictionary() -> void:
	_transition(Screen.DICTIONARY)
	dictionary_screen = DictionaryScreen.new()
	_mount(dictionary_screen)
	dictionary_screen.populate(profile, corpus, _show_menu)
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

func _confirm_profile_reset() -> void:
	_confirm("Reset player profile?", "Delete saved discoveries and history?", "Reset profile", func() -> void:
		if persistence.reset_profile(profile):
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
		var generated := LevelGenerator.generate(challenge.seed)
		if generated == null:
			return
		var context := CampaignAttempt.new()
		context.daily = {"date": challenge.date, "ruleset": DailyChallenge.RULESET, "official": official}
		_begin_campaign(Session.new(generated.level, corpus), context)
	if official:
		var message := "Starting uses your one official attempt for %s UTC. You can resume from the menu." % challenge.date
		if _active_attempt() != null:
			message += "
" + _replacement_message()
		_confirm("Start official attempt?", message, "Start official attempt", begin)
	else:
		_confirm_replacement("Start practice?", "Start practice", begin)
