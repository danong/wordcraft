extends Control

const BOTTLE := preload("res://assets/ink/inkwell.svg")
const Motion := preload("res://src/presentation/motion.gd")
const Ink := preload("res://src/presentation/ink.gd")

const CombatRuntime := preload("res://src/combat.gd")
const Session := preload("res://src/session.gd")
const UI := preload("res://src/ui_theme.gd")
const BoardView := preload("res://src/board_view.gd")
const RackView := preload("res://src/rack_view.gd")
const TowerInspector := preload("res://src/tower_inspector.gd")

signal pause_requested

const PaperNote := preload("res://src/tutorial_note.gd")
const TUTORIAL_COPY := [
	"Your goal is to defend the core against waves of enemies. Any word you can " +
	"spell from the tray can become a tower. Try placing one on the map.",
	"The more Scrabble points a word is worth, the more powerful its tower. Some " +
	"words have special elemental properties, too. Try building another tower!",
	"You can sell a word for its score in Ink, or earn one Ink for every unused " +
	"tile when a wave begins. Spend it on perks and extra letters. Whenever you're " +
	"ready, start the first wave.",
	"Here's a little trick: spelling words with the initials of neighboring towers " +
	"makes them stronger. Think carefully about where you place your next tower.",
]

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
var publish_button: Button
var reroll_button: Button
var pause_button: Button
var coin_label: Label
var shop_button: Button
var shop := preload("res://src/shop_view.gd").new()
var page: VBoxContainer
var hint_button: Button
var recap: Label
var note: Label
var fast := false
var core_flash := 0.0
var selected: TowerInstance
var hovered := Vector2i(-1, -1)
var preview_ink := UI.ACCENT
var preview_range := 0.0
var preview_letter := ""
var preview_upgrade := false
var upgrade_slot := -1
var preview_words: Array[Dictionary] = []

const TRAY_GAP := 24

var _tutorial_note: PanelContainer
var _tutorial_lesson := -1
var _card_left := false
var _draft_hidden := false

var _card := VBoxContainer.new()
var _stamp_area := Control.new()
var _discovery: Label
var _queue: Array[Combat.Reaction] = []
var _slide: Tween
var _confirm: Button
var _card_open := false
var _slide_progress := 1.0
var _fit: Button
var _fingers: Dictionary[int, Vector2] = {}
var _pinching := false
var _drag_preview := false
var _dragging := false
var _mouse_button := MOUSE_BUTTON_NONE
var _origin := Vector2.ZERO
var _pinch_span := 0.0
var _pinch_zoom := 1.0

func _draw() -> void:
	if board and board.is_inside_tree():
		board.draw_paper(self)

func _discovered(word: String) -> void:
	if is_instance_valid(_discovery):
		if _discovery.get_parent() != _stamp_area:
			_discovery.get_parent().queue_free()
		else:
			_discovery.queue_free()
	_discovery = UI.stamp(_stamp_area, "+ " + word, UI.WORD, not reduced_motion)
	Motion.retire(_discovery, reduced_motion)

func _next_stamp() -> void:
	if _queue.is_empty() or is_instance_valid(_discovery):
		return
	var event := _queue.pop_front() as Combat.Reaction
	var area := Control.new()
	area.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	area.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(area)
	area.size = Vector2(166,54)
	area.position = _stamp_area.global_position - global_position - Vector2(44,0)
	if UI.phone:
		area.position = rack_view.sell_slot.global_position - global_position
		area.position.x += (rack_view.sell_slot.size.x - area.size.x) / 2
	var pigment := Ink.color(Ink.PLATES[event.id][0])
	_discovery = UI.stamp(area,event.id.to_upper(),pigment,not reduced_motion)
	area.draw.connect(func() -> void:
		Ink.reaction(area,Vector2(22,26),15,event.id,0.48)
		if event.special == "" and event.id != "shatter":
			Ink.mark(area,Vector2(9,45),6,event.previous)
			Ink.mark(area,Vector2(33,45),6,event.incoming))
	Motion.retire(area, reduced_motion)

func _show_card(active: bool) -> void:
	if _card_open == active:
		return
	if active and not UI.phone:
		_card_left = false
		_choose_card_side(selected.cell if selected != null else hovered)
	_card_open = active
	if _slide:
		_slide.kill()
	var target := 0.0 if active else 1.0
	if reduced_motion or UI.phone:
		_set_slide(target)
		return
	_slide = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_slide.tween_method(_set_slide, _slide_progress, target, 0.22)

func _choose_card_side(cell: Vector2i) -> void:
	if cell.x < 0:
		return
	var x := board.cell_center(cell).x
	var half_cell := board.map_rect.size.x / session.level.size.x / 2
	var clearance := TowerInspector.CARD_WIDTH + 10 + half_cell
	if (_card_left and x < clearance) or (not _card_left and board.size.x - x < clearance):
		_card_left = not _card_left
	_set_slide(_slide_progress)

func _set_slide(progress: float) -> void:
	_slide_progress = progress
	_card.visible = progress < 1.0
	if UI.phone:
		return
	var edge := board.position.x
	if not _card_left:
		edge += board.size.x - _card.size.x
	var travel := _card.size.x + 44
	_card.position.x = edge + progress * (-travel if _card_left else travel)
	_stamp_area.position.x = edge if _card_left else edge + _card.size.x - _stamp_area.size.x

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
	var title := UI.label(session.level.seed_word if not session.level.seed_word.is_empty() else "Wordcraft", 23, UI.ACCENT)
	header.add_child(title)
	title.visible = not UI.phone

	phase_label = UI.label("", 16, UI.MUTED)
	phase_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	phase_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT if UI.phone else HORIZONTAL_ALIGNMENT_CENTER
	header.add_child(phase_label)
	var phase_mark := UI.wash(0.16, UI.BURN)
	phase_label.draw.connect(func() -> void:
		if combat.active:
			var face := phase_label.get_theme_font("font")
			var width := face.get_string_size(phase_label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
			var x := 0.0 if UI.phone else (phase_label.size.x - width) / 2
			phase_label.draw_style_box(phase_mark, Rect2(x - 3, 0, 48 if UI.phone else 65, phase_label.size.y)))
	coin_label = UI.label("", 15, UI.WORD)
	if not session.level.balance.elemental and session.combat.pool_limit >= 0:
		UI.stat_tooltip(coin_label, "Tower income per wave: %d per tower, %d total. Clear reward: %d." % [
			session.combat.producer_limit, session.combat.pool_limit, session.level.balance.reward])
	header.add_child(coin_label)
	header.add_child(VSeparator.new())
	speed_button = UI.button(header, "Speed ×1", _toggle_speed)
	if UI.phone:
		speed_button.custom_minimum_size.x = 56
		_update_speed()
	wave_button = UI.button(header, "Start wave", _start_wave)
	if UI.phone:
		wave_button.text = "Start"
		wave_button.draw.connect(func() -> void:
			if session.level.balance.elemental and not wave_button.disabled and session.rack.length():
				Ink.drop(wave_button,Vector2(wave_button.size.x-5,wave_button.size.y/2),3,Vector2.DOWN,UI.WORD))
	wave_button.add_theme_font_override("font", UI.DISPLAY)
	pause_button = UI.button(header, "Pause", _request_pause)
	page.add_child(HSeparator.new())
	var body := Control.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var workspace := BoxContainer.new() if UI.phone else null
	if UI.phone:
		workspace.size_flags_vertical = SIZE_EXPAND_FILL
		page.add_child(workspace)
		body.size_flags_horizontal = SIZE_EXPAND_FILL
		workspace.add_child(body)
	else:
		page.add_child(body)
	board = BoardView.new()
	board.feedback.bind(combat)
	session.reaction_discovered.connect(func(event: Combat.Reaction) -> void: _queue.append(event))
	body.add_child(board)
	board.mouse_filter = MOUSE_FILTER_STOP
	_fit = UI.button(header, "Fit", func() -> void: _navigate(Vector2.ZERO, 0.0))
	header.move_child(_fit, 1)
	_fit.hide()
	board.resized.connect(_cancel_gesture)

	var tray := BoxContainer.new()
	tray.add_theme_constant_override("separation", TRAY_GAP)
	var paper := UI.stock()
	paper.bg_color = Color("#efe9d9")
	paper.set_border_width_all(0)
	paper.border_width_top = 1
	tray.draw.connect(func() -> void:
		tray.draw_style_box(paper, Rect2(Vector2.ZERO, tray.size).grow(12)))
	if UI.phone:
		workspace.add_child(tray)
		tray.vertical = true
		tray.alignment = BoxContainer.ALIGNMENT_CENTER
		tray.custom_minimum_size.x = 500
		tray.add_theme_constant_override("separation", 6)
	else:
		page.add_child(tray)
	rack_view = RackView.new()
	rack_view.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tray.add_child(rack_view)
	rack_view.setup(session)
	rack_view.composition_changed.connect(_composition_changed)
	rack_view.unavailable_letter.connect(_unavailable_letter)
	rack_view.expansion_requested.connect(_expand_rack)
	rack_view.wildcard_requested.connect(shop.letters.bind(false))
	_card.mouse_filter = MOUSE_FILTER_STOP
	if UI.phone:
		add_child(_card)
		var bar := HBoxContainer.new()
		_card.add_child(bar)
		UI.button(bar, "Close", _dismiss)
		_confirm = UI.button(bar, "Place", _commit)
		_confirm.size_flags_horizontal = SIZE_EXPAND_FILL
		_stamp_area.size_flags_horizontal = SIZE_EXPAND_FILL
		bar.add_child(_stamp_area)
		_stamp_area.hide()
		var align := func() -> void:
			_card.position = tray.position + workspace.position + page.position
			_card.size = tray.size
		tray.item_rect_changed.connect(align)
		workspace.item_rect_changed.connect(align)
		board.gui_input.connect(_touch_board)
	else:
		body.add_child(_card)
		board.pan_clearance = TowerInspector.CARD_WIDTH + 20
	_card.visible = false
	_card.draw.connect(_draw_card.bind(_card))
	UI.head_rule(_card, 10, UI.ACCENT)
	inspector = TowerInspector.new()
	inspector.close_requested.connect(_dismiss)
	inspector.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_card.add_child(inspector)
	_stamp_area.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if not UI.phone:
		_stamp_area.size = Vector2(122, 40)
		body.add_child(_stamp_area)
	if UI.phone:
		inspector.slot_chosen.connect(_choose_slot)
	else:
		inspector.slot_chosen.connect(_upgrade_slot)
		inspector.slot_previewed.connect(_preview_slot)
		inspector.slot_exited.connect(_exit_slot)
		tray.add_child(VSeparator.new())
	var sidebar := VBoxContainer.new()
	if UI.phone:
		sidebar.custom_minimum_size.x = 310
	sidebar.alignment = BoxContainer.ALIGNMENT_CENTER
	sidebar.add_theme_constant_override("separation", 6)
	tray.add_child(sidebar)
	note = UI.label("", 14, UI.MUTED)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.custom_minimum_size.y = 38
	if session.level.balance.elemental:
		var message_area := Control.new()
		message_area.custom_minimum_size.y = 42
		sidebar.add_child(message_area)
		message_area.add_child(note)
		note.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		note.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		note.max_lines_visible = 2
		note.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	else:
		sidebar.add_child(note)
	recap = Label.new()
	sidebar.add_child(recap)
	recap.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	recap.add_theme_color_override("font_color", UI.MUTED)
	recap.clip_text = true
	recap.custom_minimum_size.y = 38
	recap.visible = false
	recap.add_theme_font_size_override("font_size", 13)
	add_child(shop)
	shop.setup(session, page, rack_view, sidebar, _refresh)
	if session.level.balance.elemental:
		shop.strip.reparent(note.get_parent(), false)
		shop.strip.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		note.hide()
	var actions := HBoxContainer.new()
	sidebar.add_child(actions)
	actions.alignment = BoxContainer.ALIGNMENT_END
	if UI.phone:
		UI.button(actions, "Clear", clear_escape_context)
		actions.alignment = BoxContainer.ALIGNMENT_CENTER
	hint_button = UI.button(actions, "Hint", _hint)
	reroll_button = UI.button(actions, "Reroll", _reroll)
	shop_button = UI.button(actions, "Shop", shop.open)
	shop_button.visible = session.level.balance.wordplay and not session.level.balance.elemental
	if session.level.balance.elemental:
		rack_view.sell_slot.show()
		publish_button = UI.button(rack_view.sell_slot, "Sell", _publish)
		publish_button.custom_minimum_size = Vector2(290,72) if UI.phone else Vector2(210,34)
		publish_button.add_theme_color_override("font_color",UI.ACCENT)
		publish_button.draw.connect(_draw_sell)
	var fit_card := func() -> void:
		if body.size.y < 40:
			return
		_card.size = Vector2(TowerInspector.CARD_WIDTH,
			minf(inspector.content_height(), minf(body.size.y - 32, 410)))
		_card.position.y = 16
		_stamp_area.position.y = minf(body.size.y - 56, _card.position.y + _card.size.y + 26)
		_set_slide(_slide_progress)
	if not UI.phone:
		inspector.content_changed.connect(fit_card)
	var fit_board := func() -> void:
		if body.size.y < 40:
			return
		if not UI.phone:
			sidebar.custom_minimum_size.x = maxf(roundf(page.size.x * 0.30),
				actions.get_combined_minimum_size().x)
		var extra := maxf(0, page.position.x - 28)
		var available := Vector2(size.x - 56, body.size.y - 32)
		board.position = Vector2(-extra, 16)
		if UI.phone:
			available = body.size - Vector2(16, 24)
			board.position = Vector2(8, 12)
		board.fit(session.level.size, available)
		if not UI.phone:
			fit_card.call()
		queue_redraw()
	body.resized.connect(fit_board)
	board.fit(session.level.size, Vector2(700, 575))
	var center_page := func() -> void:
		var inset := maxf(28, (size.x - 1064) / 2)
		if UI.phone:
			var portrait := size.y >= size.x
			if workspace.vertical != portrait:
				workspace.vertical = portrait
				rack_view.refresh.call_deferred()
			inset = 18
		page.offset_left = inset
		page.offset_right = -inset
		page.offset_top = 16
		page.offset_bottom = -20
	resized.connect(center_page)
	resized.connect(fit_board)
	center_page.call()
	if session.is_tutorial:
		PaperNote.underline(rack_view.rack_title, func() -> bool: return _tutorial_lesson == 0, "Rack")
		PaperNote.pointer(publish_button, func() -> bool: return _tutorial_lesson == 2)
		PaperNote.underline(coin_label, func() -> bool: return _tutorial_lesson == 2)
	_refresh()
	if not session.corpus_ready:
		note.text = "The playable corpus failed to load."
		_show_recap(null)
		push_error("Playable corpus is missing or invalid.")
	else:
		print("WORDCRAFT_READY ", session.level.seed_word)

func set_interactive(enabled: bool) -> void:
	_cancel_gesture()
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

func _show_recap(tower: TowerInstance) -> void:
	if session.level.balance.elemental:
		note.visible = not note.text.is_empty()
		shop.strip.visible = not note.visible and not session.buff.is_empty()
		return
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

func clear_escape_context() -> bool:
	if shop.popup != null:
		shop.close()
		return true
	if rack_view.candidate.is_empty() and selected == null:
		return false
	selected = null
	upgrade_slot = -1
	rack_view.clear_draft()
	_refresh()
	return true

func _draw_sell() -> void:
	var button := publish_button
	var tint := UI.MUTED if button.disabled else UI.ACCENT
	button.draw_rect(Rect2(Vector2.ZERO, button.size).grow(-2), tint, false, 1.5)
	var p := Vector2(22, button.size.y/2)
	button.draw_texture_rect(BOTTLE, Rect2(p - Vector2(13,13), Vector2(26,26)), false, tint)

func _transfer(points: PackedVector2Array, value := 0) -> void:
	if points.is_empty() or not session.level.balance.elemental:
		return
	var transfer := preload("res://src/presentation/ink_transfer.gd").new()
	add_child(transfer)
	transfer.play(points,coin_label,value,reduced_motion)

func _start_wave() -> void:
	if not accepting_input:
		return
	var points := rack_view.ink_sources() if session.level.balance.elemental else PackedVector2Array()
	if not session.start_wave():
		return
	_transfer(points)
	rack_view.clear_draft()
	board.feedback.reset()
	print("WORDCRAFT_WAVE ", combat.wave)
	note.text = ""
	_dismiss()

func _toggle_speed() -> void:
	if not accepting_input:
		return
	fast = not fast
	_update_speed()

func _update_speed() -> void:
	speed_button.text = ("" if UI.phone else "Speed ") + ("×2" if fast else "×1")

func _physics_process(delta: float) -> void:
	if not accepting_input:
		return
	_next_stamp()
	if board.feedback.advance(delta):
		board.queue_redraw()
	if core_flash > 0.0:
		core_flash = maxf(0.0, core_flash - delta)
		_update_phase()
		_update_board()
	if not combat.active:
		return
	var previous_core := combat.core
	for tick: int in (2 if fast else 1):
		if session.step():
			if combat.outcome != "lost" and not reduced_motion:
				board.feedback.clear_time = 0.48
			note.text = ""
			if combat.outcome.is_empty():
				selected = null
				upgrade_slot = -1
				print("WORDCRAFT_CLEARED ", combat.wave, " RACK ", session.rack.length())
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
	_draft_hidden = false
	upgrade_slot = -1
	note.text = ""
	_refresh()

func _unavailable_letter(letter: String) -> void:
	note.text = "No %s tile available." % letter
	_show_recap(null)

func _update_phase() -> void:
	var phase := "Defend" if combat.active else "Build"
	if not combat.outcome.is_empty():
		phase = "Victory" if combat.outcome == "won" else "Defeat"
	var ink := UI.BURN.darkened(0.22) if combat.active else UI.MUTED
	phase_label.add_theme_color_override("font_color", UI.DANGER if core_flash > 0.0 else ink)
	coin_label.text = ("Ink %d" if session.level.balance.elemental else "Coins %d") % session.coins
	if UI.phone:
		phase_label.text = "Wave %d/%d   Core %d" % [combat.wave, session.level.wave_count, combat.core]
	else:
		phase_label.text = "%s     Wave %d/%d     Core %d/%d" % [phase, combat.wave,
			session.level.wave_count, combat.core, session.level.initial_core]

func _draw_card(card: Control) -> void:
	var stock := UI.stock()
	stock.bg_color = Color("#fff2d9")
	card.draw_style_box(stock, Rect2(Vector2.ZERO, card.size).grow(10))
	card.draw_line(Vector2(-5, 1), Vector2(-5, card.size.y + 6), Color(UI.DANGER, 0.52))

func _publish() -> void:
	var word := rack_view.candidate
	var points := rack_view.ink_sources(true)
	if session.publish(word):
		_transfer(points, Session.score(word))
		print("WORDCRAFT_PUBLISHED ", word)
		rack_view.clear_draft()
		_refresh()

func _refresh_tutorial() -> void:
	var lesson := -1
	if session.can_build():
		if combat.wave == 0 and session.tutorial_step <= 2:
			lesson = session.tutorial_step
		elif combat.wave == 1 and session.tutorial_step == 3:
			lesson = 3
	if lesson == _tutorial_lesson:
		return
	_tutorial_lesson = lesson
	board.tutorial_lesson = lesson
	inspector.highlight_score = lesson == 1
	for target in [rack_view.rack_title, publish_button, coin_label]:
		target.queue_redraw()
	if _tutorial_note != null:
		page.remove_child(_tutorial_note)
		_tutorial_note.queue_free()
		_tutorial_note = null
	if lesson >= 0:
		var paper := PaperNote.new(TUTORIAL_COPY[lesson], 380)
		_tutorial_note = paper
		page.add_child(paper)
		paper.size_flags_horizontal = [
			SIZE_SHRINK_BEGIN, SIZE_SHRINK_END, SIZE_SHRINK_END, SIZE_SHRINK_CENTER][lesson]
		page.move_child(paper, 3 if lesson == 0 or (lesson == 1 and UI.phone) else 2)
		paper.reveal()
		if lesson == 3:
			paper.action("Dismiss", func() -> void:
				session.dismiss_tutorial()
				_refresh())

func _refresh() -> void:
	if session.is_tutorial:
		_refresh_tutorial()
	_update_phase()
	rack_view.modulate.a = 0.58 if combat.active else 1.0
	wave_button.disabled = not session.can_build()
	if session.level.balance.elemental:
		wave_button.text = "Start" if UI.phone else "Start wave"
		if session.can_build() and session.rack.length():
			wave_button.text += (" +%d" if UI.phone else " · +%d Ink") % session.rack.length()
	shop.refresh_items()
	shop_button.disabled = not session.can_build()
	hint_button.disabled = not session.can_build()
	var cost := session.reroll_cost()
	reroll_button.text = "Reroll %d" % cost if cost > 0 else "Reroll free"
	reroll_button.disabled = not session.can_reroll()
	reroll_button.tooltip_text = "Need %d more coins" % (cost - session.coins) if session.coins < cost else ""
	rack_view.refresh()
	_update_hover()

func _update_hover() -> void:
	preview_ink = UI.ACCENT
	preview_range = 0.0
	preview_letter = ""
	preview_upgrade = false
	preview_words = []
	var candidate := rack_view.candidate
	if publish_button != null:
		var valid := session.word_error(candidate).is_empty()
		publish_button.disabled = session.published or not valid or not session.can_build()
		publish_button.text = "Sold" if session.published else "Sell"
		if not publish_button.disabled:
			publish_button.text = "Sell · +%d Ink" % Session.score(candidate)
		publish_button.queue_redraw()
		reroll_button.tooltip_text = ""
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

	board.preview_influence = prospective.influence if placement and prospective else null
	var upgrade_word := candidate if showing != null and session.can_build() else ""
	var slot_actions := showing != null and showing == selected
	var upgrade_error := session.upgrade_error(upgrade_word, showing.cell, 0) if not upgrade_word.is_empty() else ""
	var show_draft := placement != null if UI.phone else not candidate.is_empty() and not _draft_hidden
	_show_card(definition != null and (selected != null or show_draft))
	if UI.phone:
		_confirm.visible = placement != null
		_stamp_area.visible = not _confirm.visible
		_confirm.text = "Place " + candidate
		if placement != null and session.construction_cost() > 0:
			var unit := "Ink" if session.level.balance.elemental else "coin"
			_confirm.text += "  ·  %d " % session.construction_cost() + unit
	inspector.mastered = session.level.balance.elemental and knowledge.mastered(candidate)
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
	if session.level.balance.elemental:
		return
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
	var new_entry := not knowledge.knows(word, WordKnowledge.Role.UPGRADE)
	note.text = session.upgrade(word, selected.cell, slot)
	if note.text.is_empty():
		board.impress(selected.cell)
		if new_entry:
			_discovered(word)
		rack_view.clear_draft()
		upgrade_slot = -1
		note.text = ""
		print("WORDCRAFT_UPGRADED ", word, " SLOT ", slot + 1, " ", "REPLACED" if replacement else "ADDED")
	_refresh()

func _tower_reach(configuration: TowerConfiguration) -> float:
	var reach := 0.0
	for resolved: ResolvedBehavior in configuration.behaviors:
		var prior := reach
		if not resolved.behavior.delivery.is_empty():
			reach = maxf(reach, resolved.parameters.reach)
		elif resolved.behavior.targeting in [GameplayBehavior.Targeting.NEARBY_ALLIES, GameplayBehavior.Targeting.NEARBY_DEATH]:
			reach = maxf(reach, resolved.parameters.radius)
		if reach > prior:
			preview_ink = UI.behavior_color(resolved.behavior)
	return reach

func _update_board() -> void:
	board.update_view(session, hovered, selected, preview_letter, preview_range, preview_words,
			preview_upgrade, core_flash, preview_ink)

func _over_card() -> bool:
	return _card.visible and _card.get_global_rect().grow(10).has_point(get_global_mouse_position())

func _input(event: InputEvent) -> void:
	if shop.popup != null and accepting_input and event is InputEventKey:
		shop.select_key(event)
	if shop.popup != null or not accepting_input:
		return
	if event is InputEventKey:
		if (publish_button and event.pressed and not event.echo and event.keycode == KEY_ENTER
				and event.ctrl_pressed and not publish_button.disabled):
			_publish()
			get_viewport().set_input_as_handled()
			return
		if not event.is_action("pause"):
			rack_view.compose(event)
	elif event is InputEventMouseButton and not UI.phone:
		var point := board.get_local_mouse_position()
		var inside := Rect2(Vector2.ZERO, board.size).has_point(point) and not _over_card()
		if event.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_MIDDLE]:
			if event.pressed and inside and _mouse_button == MOUSE_BUTTON_NONE:
				_mouse_button = event.button_index
				_origin = point
			elif not event.pressed and event.button_index == _mouse_button:
				var click := inside and not _dragging and _origin.distance_to(point) < 5
				_cancel_gesture()
				hovered = board.cell_at(point) if inside else Vector2i(-1, -1)
				_update_hover()
				if click and not event.canceled and event.button_index == MOUSE_BUTTON_LEFT:
					_board_click(board.cell_at(point))
		elif inside and event.pressed and event.button_index in [
				MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			var direction := 1 if event.button_index == MOUSE_BUTTON_WHEEL_UP else -1
			# Web wheel events can report pixel deltas instead of notch fractions.
			var steps := minf(absf(event.factor), 1.0) if event.factor else 1.0
			_navigate(point, pow(1.2, direction * steps))
	elif event is InputEventMouseMotion and not UI.phone:
		if _mouse_button != MOUSE_BUTTON_NONE:
			var delta := board.get_local_mouse_position() - _origin
			if not _dragging and delta.length() < 5:
				return
			var shift: Vector2 = event.relative if _dragging else delta
			if not _dragging:
				_dragging = true
				hovered = Vector2i(-1, -1)
				_update_hover()
				board.mouse_default_cursor_shape = CURSOR_DRAG
			_navigate(Vector2.ZERO, 1.0, shift)
			return
		var next_cell := Vector2i(-1, -1) if _over_card() else board.cell_at(board.get_local_mouse_position())
		if next_cell != hovered:
			hovered = next_cell
			upgrade_slot = -1
			_update_hover()

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_cancel_gesture()

func _dismiss() -> void:
	_draft_hidden = not rack_view.candidate.is_empty()
	hovered = Vector2i(-1, -1)
	selected = null
	upgrade_slot = -1
	_refresh()

func _navigate(anchor: Vector2, factor: float, shift := Vector2.ZERO) -> void:
	board.navigate(anchor, factor, shift)
	_fit.visible = board.zoom > 1.0
	queue_redraw()
	if not UI.phone and not _dragging:
		hovered = Vector2i(-1, -1) if _over_card() else board.cell_at(board.get_local_mouse_position())
		_update_hover()

func _cancel_gesture() -> void:
	_fingers.clear()
	_pinching = false
	_mouse_button = MOUSE_BUTTON_NONE
	if _dragging:
		board.mouse_default_cursor_shape = CURSOR_ARROW
	_dragging = false

func _target(point: Vector2, dragging := false) -> void:
	hovered = board.cell_at(point)
	selected = null if dragging else session.tower_at(hovered)
	upgrade_slot = -1
	_refresh()

func _touch_board(event: InputEvent) -> void:
	if not accepting_input or shop.popup != null:
		return
	if event is InputEventMouseButton:
		if (event.device != InputEvent.DEVICE_ID_EMULATION and _fingers.is_empty()
				and not event.pressed and not event.canceled and event.button_index == MOUSE_BUTTON_LEFT
				and Rect2(Vector2.ZERO, board.size).has_point(event.position)):
			_target(event.position)
		return
	if event is InputEventScreenDrag:
		_drag(event.index, event.position)
		return
	if not event is InputEventScreenTouch:
		return
	if event.canceled:
		_cancel_gesture()
	elif event.pressed:
		if _fingers.is_empty():
			_origin = event.position
			_drag_preview = _confirm.visible and selected == null and board.cell_at(_origin) == hovered
		else:
			_pinching = true
		_fingers[event.index] = event.position
		_begin_pinch()
	elif _fingers.erase(event.index):
		if not _pinching and (not _dragging or _drag_preview):
			_target(event.position, _dragging)
		if _fingers.is_empty():
			_cancel_gesture()
		else:
			_begin_pinch()

func _begin_pinch() -> void:
	if _fingers.size() == 2:
		var points := _fingers.values()
		_pinch_span = maxf(points[0].distance_to(points[1]), 1.0)
		_pinch_zoom = board.zoom

func _drag(index: int, point: Vector2) -> void:
	if not _fingers.has(index):
		return
	var previous := _fingers[index]
	_fingers[index] = point
	if _pinching:
		if _fingers.size() == 2:
			var indices := _fingers.keys()
			var other := _fingers[indices[1] if indices[0] == index else indices[0]]
			var factor := _pinch_zoom * point.distance_to(other) / (_pinch_span * board.zoom)
			_navigate((previous + other) / 2, factor, (point - previous) / 2)
		return
	if not _dragging and _origin.distance_to(point) < 8:
		return
	_dragging = true
	if _drag_preview:
		_target(point, true)
	else:
		_navigate(Vector2.ZERO, 1.0, point - previous)

func _choose_slot(slot: int) -> void:
	_preview_slot(slot)
	if not rack_view.candidate.is_empty():
		_confirm.visible = true
		_stamp_area.hide()
		_confirm.text = ("Replace " if selected.upgrades[slot] else "Install ") + rack_view.candidate

func _commit() -> void:
	if selected != null and upgrade_slot >= 0:
		_upgrade_slot(upgrade_slot)
	elif selected == null:
		_board_click(hovered)
		if session.level.balance.elemental:
			return
	if rack_view.candidate.is_empty():
		_dismiss()

func _board_click(cell: Vector2i) -> void:
	if not accepting_input:
		return
	if not session.level.contains(cell):
		return
	var tower := session.tower_at(cell)
	if tower != null:
		_draft_hidden = false
		selected = tower
		upgrade_slot = -1
		note.text = ""
		var word := rack_view.candidate
		var slot := tower.upgrades.find(null)
		if (not session.level.balance.elemental and not word.is_empty()
				and session.can_build() and slot >= 0):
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
		var new_entry := not knowledge.knows(word, WordKnowledge.Role.TOWER)
		board.remember_elements()
		note.text = session.place(word, cell)
		if note.text.is_empty():
			board.impress(cell)
			if new_entry:
				_discovered(word)
			rack_view.clear_draft()
			selected = session.tower_at(cell)
			var kind := "STANDARD" if selected.definition.entry.standard else "CATALOG"
			print("WORDCRAFT_PLACED ", word, " ", kind)
			note.text = ""
	else:
		selected = null
		upgrade_slot = -1
		note.text = ""
	if _card_open and selected != null and not UI.phone:
		_choose_card_side(selected.cell)
	_refresh()
