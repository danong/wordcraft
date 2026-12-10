extends Control

const CombatRuntime := preload("res://src/combat.gd")
const Session := preload("res://src/session.gd")
const LevelGenerator := preload("res://src/level_generator.gd")
const UI := preload("res://src/ui_theme.gd")
const BoardView := preload("res://src/board_view.gd")
const RackView := preload("res://src/rack_view.gd")
const SeedSelection := preload("res://src/seed_selection.gd")
const TowerInspector := preload("res://src/tower_inspector.gd")

var session: Session
var corpus: PlayableCorpus
var _page: Control
var seed_selection: SeedSelection
var new_run_button: Button
var new_run_dialog: ConfirmationDialog
var combat: CombatRuntime:
	get:
		return session.combat
var board: BoardView
var rack_view: RackView
var inspector: TowerInspector
var phase_label: Label
var wave_button: Button
var speed_button: Button
var reroll_button: Button
var restart_button: Button
var coin_label: Label
var hint_button: Button
var note: Label
var fast := false
var core_flash := 0.0
var selected: TowerInstance
var hovered := Vector2i(-1, -1)
var preview_range := 0.0
var preview_letter := ""
var preview_upgrade := false
var upgrade_slot := -1
var preview_words: Array[Dictionary] = []

func _development_seed() -> String:
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--seed-word="):
			return argument.trim_prefix("--seed-word=")
	return ""

func _select_seed(raw: String) -> String:
	var word := corpus.seed_word(raw)
	if word.is_empty():
		return "Seed must be a playable word of 3–10 letters."
	var generated := LevelGenerator.generate(word)
	if generated == null:
		return "Level generation failed."
	_show_run(Session.new(generated.level, PackedStringArray(), "", "", corpus))
	return ""

func _ready() -> void:
	theme = UI.create()
	corpus = session.corpus if session != null else PlayableCorpus.new()
	if session != null:
		_show_run(session)
		return
	if "--authored" in OS.get_cmdline_user_args():
		_show_run(Session.new(null, PackedStringArray(), "", "", corpus))
		return
	var raw := _development_seed()
	var feedback := ""
	if not raw.is_empty():
		feedback = _select_seed(raw)
		if feedback.is_empty():
			return
	_show_selection(raw, feedback)

func _clear_page() -> void:
	selected = null
	upgrade_slot = -1
	if _page != null:
		remove_child(_page)
		_page.queue_free()
		_page = null
	seed_selection = null
	hovered = Vector2i(-1, -1)
	core_flash = 0.0
	fast = false
	# Detached controls may retain drafts and towers until the end of this frame.
	board = null
	rack_view = null
	inspector = null

func _show_selection(previous := "", feedback := "") -> void:
	_clear_page()
	session = null
	seed_selection = SeedSelection.new()
	_page = seed_selection
	add_child(seed_selection)
	seed_selection.setup(corpus, previous, feedback)
	seed_selection.seed_chosen.connect(func(word: String) -> void:
		var error := _select_seed(word)
		if not error.is_empty():
			_show_selection(word, error)
	)
	print("WORDCRAFT_SEED_SELECTION")

func _new_run() -> void:
	if not combat.outcome.is_empty():
		_abandon_run()
		return
	if not is_instance_valid(new_run_dialog):
		new_run_dialog = ConfirmationDialog.new()
		new_run_dialog.title = "Start a new run?"
		new_run_dialog.dialog_text = "Progress in this campaign will be lost."
		new_run_dialog.ok_button_text = "New run"
		new_run_dialog.unresizable = true
		new_run_dialog.transient = true
		new_run_dialog.exclusive = true
		new_run_dialog.theme = theme
		new_run_dialog.confirmed.connect(_abandon_run)
		add_child(new_run_dialog)
	new_run_dialog.popup_centered(Vector2i(360, 108))
	new_run_dialog.get_cancel_button().grab_focus.call_deferred()

func _abandon_run() -> void:
	_show_selection(session.level.seed_word)

func _confirming_new_run() -> bool:
	return is_instance_valid(new_run_dialog) and new_run_dialog.visible

func _show_run(run: Session) -> void:
	_clear_page()
	session = run
	var page := VBoxContainer.new()
	_page = page
	add_child(page)
	page.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	page.offset_left = 28
	page.offset_right = -28
	page.offset_top = 16
	page.offset_bottom = -14
	page.add_theme_constant_override("separation", 9)

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 8)
	page.add_child(header)
	var title := UI.label("wordcraft", 28)
	header.add_child(title)
	if not session.level.seed_word.is_empty():
		header.add_child(UI.label(session.level.seed_word, 14, UI.WORD))
	phase_label = UI.label("", 15, UI.MUTED)
	phase_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	phase_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	header.add_child(phase_label)
	coin_label = UI.label("", 15, UI.WORD)
	header.add_child(coin_label)
	speed_button = _button(header, "Speed ×1", _toggle_speed)
	wave_button = _button(header, "Start wave", _start_wave)
	wave_button.add_theme_color_override("font_color", UI.ACCENT)
	var header_divider := HSeparator.new()
	page.add_child(header_divider)

	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 15)
	page.add_child(body)
	var workspace := VBoxContainer.new()
	workspace.add_theme_constant_override("separation", 7)
	body.add_child(workspace)
	board = BoardView.new()
	workspace.add_child(board)
	var rack_divider := HSeparator.new()
	workspace.add_child(rack_divider)
	rack_view = RackView.new()
	workspace.add_child(rack_view)
	rack_view.setup(session)
	rack_view.composition_changed.connect(_composition_changed)
	rack_view.unavailable_letter.connect(_unavailable_letter)
	rack_view.expansion_requested.connect(_expand_rack)
	var sidebar_divider := VSeparator.new()
	body.add_child(sidebar_divider)

	var sidebar := VBoxContainer.new()
	sidebar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sidebar.add_theme_constant_override("separation", 9)
	body.add_child(sidebar)
	inspector = TowerInspector.new()
	inspector.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sidebar.add_child(inspector)
	inspector.slot_previewed.connect(_preview_slot)
	inspector.slot_exited.connect(_exit_slot)
	inspector.slot_chosen.connect(_upgrade_slot)
	sidebar.add_child(HSeparator.new())
	note = UI.label("", 14, UI.MUTED)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.custom_minimum_size.y = 38
	sidebar.add_child(note)
	var actions := HBoxContainer.new()
	sidebar.add_child(actions)
	hint_button = _button(actions, "Hint", _hint)
	reroll_button = _button(actions, "Reroll", _reroll)
	restart_button = _button(actions, "Restart", _restart)
	new_run_button = _button(actions, "New run", _new_run)
	var fit_board := func() -> void:
		if _page != page:
			return
		var width := page.size.x - sidebar.get_combined_minimum_size().x \
			- sidebar_divider.get_combined_minimum_size().x - 2 * body.get_theme_constant("separation")
		var height := page.size.y - header.get_combined_minimum_size().y \
			- header_divider.get_combined_minimum_size().y - rack_view.get_combined_minimum_size().y \
			- rack_divider.get_combined_minimum_size().y \
			- 2 * (page.get_theme_constant("separation") + workspace.get_theme_constant("separation"))
		workspace.custom_minimum_size.x = clampf(width, 1.0, 700.0)
		board.fit(session.level.size, Vector2(workspace.custom_minimum_size.x, clampf(height, 1.0, 600.0)))
	# Fit against the page budget so the board's previous minimum cannot constrain its next size.
	page.resized.connect(fit_board, CONNECT_DEFERRED)
	rack_view.minimum_size_changed.connect(fit_board, CONNECT_DEFERRED)
	sidebar.minimum_size_changed.connect(fit_board, CONNECT_DEFERRED)
	fit_board.call()
	_refresh()
	if not session.corpus_ready:
		note.text = "The playable corpus failed to load."
		push_error("Playable corpus is missing or invalid.")
	else:
		print("WORDCRAFT_READY ", session.level.seed_word)

func _button(parent: Container, value: String, callback: Callable) -> Button:
	var button := Button.new()
	button.text = value
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.pressed.connect(callback)
	parent.add_child(button)
	return button

func _start_wave() -> void:
	if not session.start_wave():
		return
	rack_view.clear_draft()
	print("WORDCRAFT_WAVE ", combat.wave)
	note.text = ""
	_refresh()

func _toggle_speed() -> void:
	fast = not fast
	speed_button.text = "Speed ×2" if fast else "Speed ×1"

func _restart() -> void:
	_show_run(session.restart())
	print("WORDCRAFT_RESTARTED")

func _physics_process(delta: float) -> void:
	if session == null or _confirming_new_run():
		return
	if core_flash > 0.0:
		core_flash = maxf(0.0, core_flash - delta)
		_update_phase()
		_update_board()
	if not combat.active:
		return
	var previous_core := combat.core
	for tick: int in (2 if fast else 1):
		if session.step():
			if combat.outcome.is_empty():
				note.text = ""
				print("WORDCRAFT_CLEARED ", combat.wave, " RACK ", session.rack.length())
			elif combat.outcome == "won":
				note.text = "Victory. Core held for all %d waves." % session.level.wave_count
			else:
				note.text = "Defeat. The core fell."
			_refresh()
			break
	if combat.core < previous_core:
		core_flash = 0.42
	_update_phase()
	_update_board()

func _hint() -> void:
	var options := session.hints()
	note.text = "Try " + ", ".join(options) + "." if not options.is_empty() else "Reroll letters or start the next wave."

func _reroll() -> void:
	if session.exchange():
		rack_view.clear_draft()
		note.text = ""
	_refresh()

func _expand_rack() -> void:
	if session.expand_rack():
		note.text = ""
	_refresh()

func _composition_changed() -> void:
	upgrade_slot = -1
	note.text = ""
	_refresh()

func _unavailable_letter(letter: String) -> void:
	note.text = "No %s tile available." % letter

func _update_phase() -> void:
	var phase := "DEFEND" if combat.active else "BUILD"
	if not combat.outcome.is_empty():
		phase = "VICTORY" if combat.outcome == "won" else "DEFEAT"
	phase_label.text = "%s  /  WAVE %02d/%02d  /  CORE %02d/%02d" % [phase, combat.wave,
		session.level.wave_count, combat.core, session.level.initial_core]
	phase_label.add_theme_color_override("font_color", UI.DANGER if core_flash > 0.0 else UI.MUTED)
	coin_label.text = "COINS %d" % session.coins

func _refresh() -> void:
	_update_phase()
	wave_button.disabled = not session.can_build()
	hint_button.disabled = not session.can_build()
	var cost := session.reroll_cost()
	reroll_button.text = "Reroll %d" % cost if cost > 0 else "Reroll free"
	reroll_button.disabled = not session.can_reroll()
	reroll_button.tooltip_text = "Reroll the rack and return draft tiles."
	if not session.can_build():
		reroll_button.tooltip_text = "Rerolls are available between waves."
	elif session.coins < cost:
		reroll_button.tooltip_text = "Need %d more coins to reroll." % (cost - session.coins)
	elif cost > 0:
		reroll_button.tooltip_text = "Spend %d coins to reroll the rack and return draft tiles." % cost
	rack_view.refresh()
	_update_hover()

func _update_hover() -> void:
	preview_range = 0.0
	preview_letter = ""
	preview_upgrade = false
	preview_words = []
	var candidate := rack_view.candidate
	var definition: TowerDefinition
	var tower := session.tower_at(hovered)
	var placement := session.preview_placement(candidate, hovered)
	var showing := selected
	if placement != null:
		showing = null
		definition = placement.definition
		preview_letter = definition.entry.word.left(1)
		preview_range = _tower_reach(placement.configuration)
		preview_words = placement.words
	elif tower != null:
		showing = tower
	if showing != null:
		definition = showing.definition
	elif definition == null and session.can_build():
		definition = session.definition_for(Session.normalize(candidate), false)

	var upgrade_word := candidate if showing != null and session.can_build() else ""
	var slot_actions := showing != null and showing == selected
	var upgrade_error := session.upgrade_error(upgrade_word, showing.cell, 0) if not upgrade_word.is_empty() else ""
	inspector.refresh(definition, showing, session.board_words, upgrade_word, slot_actions, upgrade_error,
		placement.configuration if placement != null else null, session.level.terrain_at(hovered))
	_show_upgrade(showing, upgrade_slot if slot_actions else -1)
	inspector.set_preview(preview_words)
	if tower != null:
		if preview_range == 0.0:
			preview_range = _tower_reach(tower.effective_configuration)
	_update_board()

func _show_upgrade(tower: TowerInstance, slot: int) -> void:
	var word := rack_view.candidate
	if tower == null or word.is_empty() or not session.can_build():
		return
	if slot == -1:
		slot = tower.upgrades.find(null)
		if slot == -1:
			slot = 0
	var error := session.upgrade_error(word, tower.cell, slot)
	if not error.is_empty():
		inspector.set_upgrade_preview(error, null, null)
		return
	var configuration := session.preview_upgrade(word, tower.cell, slot)
	var title := "%s → SLOT %d" % [word, slot + 1]
	if tower.upgrades[slot] != null:
		title = "%s REPLACES %s IN SLOT %d" % [word, tower.upgrades[slot].word, slot + 1]
	var entry := session.definition_for(word, false).entry
	var interpretation := entry.senses[entry.selected_sense] if not entry.senses.is_empty() else ""
	inspector.set_upgrade_preview(title, tower.effective_configuration, configuration, interpretation)
	if tower.cell == hovered:
		preview_upgrade = true
		preview_range = _tower_reach(configuration)

func _preview_slot(slot: int) -> void:
	if selected == null:
		return
	upgrade_slot = slot
	if not rack_view.candidate.is_empty():
		_show_upgrade(selected, slot)
	elif selected.upgrades[slot] != null:
		var upgrades := selected.upgrades.duplicate()
		upgrades[slot] = null
		var without := selected.configuration_for(selected.bonuses, upgrades).with_support(selected.support_bonuses)
		inspector.highlight_upgrade(without)
	_update_board()

func _exit_slot(slot: int) -> void:
	if upgrade_slot != slot:
		return
	upgrade_slot = -1
	if rack_view.candidate.is_empty():
		inspector.set_upgrade_preview("", null, null)
	else:
		_show_upgrade(selected, -1)
	_update_board()

func _upgrade_slot(slot: int) -> void:
	if selected == null or rack_view.candidate.is_empty():
		return
	var word := rack_view.candidate
	var replacement := selected.upgrades[slot] != null
	note.text = session.upgrade(word, selected.cell, slot)
	if note.text.is_empty():
		rack_view.clear_draft()
		upgrade_slot = -1
		note.text = ""
		print("WORDCRAFT_UPGRADED ", word, " SLOT ", slot + 1, " ", "REPLACED" if replacement else "ADDED")
	_refresh()

func _tower_reach(configuration: TowerConfiguration) -> float:
	var reach := 0.0
	for resolved: ResolvedBehavior in configuration.behaviors:
		if not resolved.behavior.delivery.is_empty():
			reach = maxf(reach, resolved.parameters.reach)
		elif resolved.behavior.targeting in [GameplayBehavior.Targeting.NEARBY_ALLIES, GameplayBehavior.Targeting.NEARBY_DEATH]:
			reach = maxf(reach, resolved.parameters.radius)
	return reach

func _update_board() -> void:
	board.update_view(session, hovered, selected, preview_letter, preview_range, preview_words, preview_upgrade, core_flash)

func _input(event: InputEvent) -> void:
	if session == null or _confirming_new_run():
		return
	if event is InputEventKey:
		if event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
			selected = null
			upgrade_slot = -1
		rack_view.compose(event)
		if event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
			_refresh()
	elif event is InputEventMouseMotion:
		var next_cell := board.cell_at(board.get_local_mouse_position())
		if next_cell != hovered:
			hovered = next_cell
			upgrade_slot = -1
			_update_hover()

	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_board_click(board.cell_at(board.get_local_mouse_position()))

func _board_click(cell: Vector2i) -> void:
	if not session.level.contains(cell):
		return
	var tower := session.tower_at(cell)
	if tower != null:
		selected = tower
		upgrade_slot = -1
		note.text = ""
		var word := rack_view.candidate
		var slot := tower.upgrades.find(null)
		if not word.is_empty() and session.can_build() and slot >= 0:
			var error := session.upgrade_error(word, cell, slot)
			if error.is_empty():
				_upgrade_slot(slot)
				return
			if session.word_error(word).is_empty():
				note.text = error
	elif not rack_view.candidate.is_empty() and session.can_build() and session.buildable(cell):
		selected = null
		upgrade_slot = -1
		var word := rack_view.candidate
		note.text = session.place(word, cell)
		if note.text.is_empty():
			rack_view.clear_draft()
			selected = session.tower_at(cell)
			var kind := "STANDARD" if selected.definition.entry.standard else "CATALOG"
			print("WORDCRAFT_PLACED ", word, " ", kind)
			note.text = ""
	else:
		selected = null
		upgrade_slot = -1
		note.text = ""
	_refresh()
