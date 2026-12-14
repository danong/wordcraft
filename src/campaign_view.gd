extends Control

const CombatRuntime := preload("res://src/combat.gd")
const Session := preload("res://src/session.gd")
const UI := preload("res://src/ui_theme.gd")
const BoardView := preload("res://src/board_view.gd")
const RackView := preload("res://src/rack_view.gd")
const TowerInspector := preload("res://src/tower_inspector.gd")

signal pause_requested

var session: Session
var knowledge: WordKnowledge
var accepting_input := false
var reduced_motion := false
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
var pause_button: Button
var coin_label: Label
var shop_button: Button
var popup: ColorRect
var page: VBoxContainer
var hint_button: Button
var recap: Button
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

func _ready() -> void:
	page = VBoxContainer.new()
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
	if session.combat.pool_limit >= 0:
		UI.stat_tooltip(coin_label, "Tower income per wave: %d per tower, %d total. Clear reward: %d." % [
			session.combat.producer_limit, session.combat.pool_limit, session.level.balance.reward])
	header.add_child(coin_label)
	speed_button = UI.button(header, "Speed ×1", _toggle_speed)
	wave_button = UI.button(header, "Start wave", _start_wave)
	wave_button.add_theme_color_override("font_color", UI.ACCENT)
	pause_button = UI.button(header, "Pause", _request_pause)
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
	rack_view.wildcard_requested.connect(_letters.bind(false))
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
	recap = UI.button(sidebar, "", _toggle_review)
	recap.toggle_mode = true
	recap.clip_text = true
	recap.custom_minimum_size.y = 38
	recap.visible = false
	recap.add_theme_font_size_override("font_size", 13)
	var actions := HBoxContainer.new()
	sidebar.add_child(actions)
	hint_button = UI.button(actions, "Hint", _hint)
	reroll_button = UI.button(actions, "Reroll", _reroll)
	shop_button = UI.button(actions, "Shop", _shop)
	shop_button.visible = session.level.balance.wordplay
	shop_button.tooltip_text = "Letters, campaign buff and perks"
	var fit_board := func() -> void:
		if not is_inside_tree():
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

func set_interactive(enabled: bool) -> void:
	accepting_input = enabled
	process_mode = Node.PROCESS_MODE_INHERIT if enabled else Node.PROCESS_MODE_DISABLED
	if enabled:
		_refresh()

func apply_settings(settings: ApplicationSettings, apply_speed := true) -> void:
	if apply_speed:
		fast = settings.speed == ApplicationSettings.Speed.DOUBLE
	reduced_motion = settings.reduced_motion
	board.reduced_motion = reduced_motion
	if reduced_motion:
		core_flash = 0.0
	_update_speed()
	_update_phase()
	_update_board()

func _request_pause() -> void:
	if accepting_input:
		pause_requested.emit()

func _toggle_review() -> void:
	board.review = recap.button_pressed
	board.queue_redraw()

func _show_recap(tower: TowerInstance) -> void:
	var report := combat.report
	recap.visible = session.can_build() and report != null and report.weakest >= 0 and note.text.is_empty() and rack_view.candidate.is_empty()
	note.visible = not recap.visible
	if not recap.visible:
		return
	var route := report.weakest
	var leaks := 0
	for count in report.leaks:
		leaks += count
	var line := "−%d HP" % leaks if leaks else "Clean"
	line += "  ·  Route %02d" % (route + 1)
	if report.leader != null:
		line += "  ·  %s %.0f dmg" % [report.leader.definition.entry.word.left(9), report.towers[report.leader].damage]
	recap.text = line
	recap.tooltip_text = "Last wave · %s\nToggle damage shading and furthest route (%d%%)." % [line, roundi(report.progress[route] * 100)]
	if tower != null:
		var stats := report.towers.get(tower) as Combat.Contribution
		if stats == null:
			recap.text = "New"
			return
		var values := PackedStringArray()
		if stats.damage > 0:
			values.append("%.0f dmg" % stats.damage if stats.damage >= 1 else "<1 dmg")
		if stats.hits:
			values.append("%d hit" % stats.hits + ("" if stats.hits == 1 else "s"))
		if stats.kills:
			values.append("%d kill" % stats.kills + ("" if stats.kills == 1 else "s"))
		if stats.coins:
			values.append("+%d coin" % stats.coins + ("" if stats.coins == 1 else "s"))
		recap.text = "  ·  ".join(values) if not values.is_empty() else "—"
		recap.tooltip_text += "\n" + recap.text

func clear_escape_context() -> bool:
	if popup != null:
		_close_popup()
		return true
	if board.review:
		recap.button_pressed = false
		_toggle_review()
		return true
	if rack_view.candidate.is_empty() and selected == null:
		return false
	selected = null
	upgrade_slot = -1
	rack_view.clear_draft()
	_refresh()
	return true

func _start_wave() -> void:
	if not accepting_input or not session.start_wave():
		return
	rack_view.clear_draft()
	recap.button_pressed = false
	board.review = false
	print("WORDCRAFT_WAVE ", combat.wave)
	note.text = ""
	_refresh()

func _toggle_speed() -> void:
	if not accepting_input:
		return
	fast = not fast
	_update_speed()

func _update_speed() -> void:
	speed_button.text = "Speed ×2" if fast else "Speed ×1"

func _physics_process(delta: float) -> void:
	if not accepting_input:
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
				selected = null
				upgrade_slot = -1
				print("WORDCRAFT_CLEARED ", combat.wave, " RACK ", session.rack.length())
			elif combat.outcome == "won":
				note.text = "Victory. Core held for all %d waves." % session.level.wave_count
			else:
				note.text = "Defeat. The core fell."
			_refresh()
			break
	if combat.core < previous_core and not reduced_motion:
		core_flash = 0.42
	_update_phase()
	_update_board()

func _hint() -> void:
	if not accepting_input:
		return
	var options := session.hints()
	note.text = "Try " + ", ".join(options) + "." if not options.is_empty() else "Reroll letters or start the next wave."

	_show_recap(null)

func _reroll() -> void:
	if not accepting_input:
		return
	if session.exchange():
		rack_view.clear_draft()
		note.text = ""
	_refresh()

func _expand_rack() -> void:
	if not accepting_input:
		return
	if session.expand_rack():
		note.text = ""
	_refresh()

func _composition_changed() -> void:
	recap.button_pressed = false
	board.review = false
	upgrade_slot = -1
	note.text = ""
	_refresh()

func _unavailable_letter(letter: String) -> void:
	note.text = "No %s tile available." % letter
	_show_recap(null)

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
	shop_button.disabled = not session.can_build()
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
	var prospective: TowerConfiguration
	var showing := selected
	if placement != null:
		showing = null
		definition = placement.definition
		preview_letter = definition.entry.word.left(1)
		preview_words = placement.words
		prospective = knowledge.placement_configuration(candidate, placement.configuration, preview_words)
		if prospective != null:
			preview_range = _tower_reach(prospective)
	elif tower != null:
		showing = tower
	if showing != null:
		definition = showing.definition
	elif definition == null and session.can_build():
		definition = session.definition_for(Session.normalize(candidate), false)
		if definition != null and knowledge.knows(candidate, WordKnowledge.Role.TOWER):
			prospective = session.preview_base(definition)

	var upgrade_word := candidate if showing != null and session.can_build() else ""
	var slot_actions := showing != null and showing == selected
	var upgrade_error := session.upgrade_error(upgrade_word, showing.cell, 0) if not upgrade_word.is_empty() else ""
	inspector.refresh(definition, showing, session.board_words, upgrade_word, slot_actions, upgrade_error,
		prospective, session.level.terrain_at(hovered) if placement != null else LevelDefinition.Terrain.ORDINARY,
		knowledge.knows(candidate, WordKnowledge.Role.TOWER))
	_show_upgrade(showing, upgrade_slot if slot_actions else -1)
	_show_recap(showing)
	var captions := PackedStringArray()
	for word: Dictionary in preview_words:
		captions.append(knowledge.board_word_caption(word))
	inspector.set_preview(captions, knowledge.has_unknown_enchantment(preview_words))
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
	var title := "%s · %d pts" % [word, Session.score(word)]
	var configuration: TowerConfiguration
	if error.is_empty():
		var destination := "Install in slot %d" % (slot + 1)
		if tower.upgrades[slot] != null:
			destination = "Replace %s in slot %d" % [tower.upgrades[slot].word, slot + 1]
		title += "\n" + destination
		if knowledge.knows(word, WordKnowledge.Role.UPGRADE):
			configuration = session.preview_upgrade(word, tower.cell, slot)
		else:
			title += "\nUndiscovered upgrade"
	else:
		title += "\n" + error
	inspector.set_upgrade_preview(title, configuration)
	if tower.cell == hovered:
		preview_upgrade = error.is_empty()
		var visible_configuration := configuration if configuration != null else tower.effective_configuration
		preview_range = _tower_reach(visible_configuration)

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
		inspector.set_upgrade_preview("", null)
	else:
		_show_upgrade(selected, -1)
	_update_board()

func _upgrade_slot(slot: int) -> void:
	if not accepting_input:
		return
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
	if popup != null or not accepting_input:
		return
	if event is InputEventKey:
		if not event.is_action("pause"):
			rack_view.compose(event)
	elif event is InputEventMouseMotion:
		var next_cell := board.cell_at(board.get_local_mouse_position())
		if next_cell != hovered:
			hovered = next_cell
			upgrade_slot = -1
			_update_hover()

	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_board_click(board.cell_at(board.get_local_mouse_position()))

func _board_click(cell: Vector2i) -> void:
	if not accepting_input:
		return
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

func _close_popup() -> void:
	if popup != null:
		remove_child(popup)
		popup.queue_free()
		popup = null
	page.process_mode = Node.PROCESS_MODE_INHERIT
	_refresh()

func _panel(title: String) -> VBoxContainer:
	_close_popup()
	page.process_mode = Node.PROCESS_MODE_DISABLED
	popup = ColorRect.new()
	popup.color = Color(0.04, 0.07, 0.08, 0.74)
	add_child(popup)
	popup.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	popup.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return UI.menu_panel(center, title, 510)

func _shop() -> void:
	var panel := _panel("Shop   /   COINS %d" % session.coins)
	var rules := session.level.balance
	var row := HBoxContainer.new()
	panel.add_child(row)
	var wild := UI.button(row, "Wildcard  %d" % rules.wildcard, func() -> void:
		if session.buy_wildcard():
			_close_popup())
	wild.disabled = session.coins < rules.wildcard or session.rack.length() >= session.rack_capacity
	wild.tooltip_text = "Add ? to an empty rack slot. Type or choose any letter."
	var swap := UI.button(row, "Swap  %d" % rules.swap, _swap)
	swap.disabled = session.coins < rules.swap or session.rack.is_empty()
	swap.tooltip_text = "Replace one tile and clear the draft."
	panel.add_child(HSeparator.new())
	if not session.buff.is_empty():
		panel.add_child(UI.label("%s  ·  %s" % [session.buff, session.buff_description(session.buff)], 15, UI.WORD))
	var cost := session.perk_cost()
	panel.add_child(UI.label("PERKS   /   %d coins" % cost if cost >= 0 else "PERKS   /   FULL", 14, UI.MUTED))
	for id: String in session.perk_offers():
		UI.choice(panel, id, Session.Passives.PERKS[id][0], _purchase_perk.bind(id), session.coins < cost)
	if not session.perks.is_empty():
		var owned := UI.label("Owned   " + " · ".join(session.perks), 14, UI.ACCENT)
		panel.add_child(owned)
		var details := PackedStringArray()
		for id in session.perks:
			details.append(id + "   " + Session.Passives.PERKS[id][0])
		UI.stat_tooltip(owned, "\n".join(details))
	_focus_panel(UI.button(panel, "Close", _close_popup))

func _purchase_perk(id: String) -> void:
	if session.buy_perk(id):
		_shop()

func _swap() -> void:
	var panel := _panel("Replace a tile")
	var grid := GridContainer.new()
	grid.columns = 8
	panel.add_child(grid)
	for index in session.rack.length():
		UI.button(grid, session.rack[index], _letters.bind(index, true)).custom_minimum_size.x = 55
	_focus_panel(UI.button(panel, "Back", _shop))

func _letters(index: int, swap: bool) -> void:
	var panel := _panel("Swap %s   /   COINS %d" % [session.rack[index], session.level.balance.swap] if swap else "Wildcard")
	var grid := GridContainer.new()
	grid.columns = 7
	panel.add_child(grid)
	for letter in "ABCDEFGHIJKLMNOPQRSTUVWXYZ":
		var button := UI.button(grid, letter, func() -> void:
			if swap:
				if session.swap_letter(index, letter):
					rack_view.clear_draft()
			else:
				rack_view.assign_wildcard(index, letter)
			_close_popup())
		button.custom_minimum_size.x = 68
		button.disabled = letter == session.rack[index]
	_focus_panel(UI.button(panel, "Back", _swap if swap else _close_popup))

func _focus_panel(back: Button) -> void:
	# Keep Tab inside the modal, including when every purchase is disabled.
	for node in popup.find_children("*", "Button", true, false):
		var first := node as Button
		if not first.disabled:
			back.focus_next = back.get_path_to(first)
			first.focus_previous = first.get_path_to(back)
			break
	back.grab_focus()
