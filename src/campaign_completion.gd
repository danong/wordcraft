extends RefCounted

const UI := preload("res://src/ui_theme.gd")

static func populate(content: Control, result: Dictionary, discoveries: PackedStringArray,
		replay: Callable, new_run: Callable, main_menu: Callable, changes: Progression.Changes) -> void:
	var daily: Dictionary = result.get("daily", {})
	var won: bool = result.result == "won"
	var menu := UI.menu_panel(content, "VICTORY" if won else "DEFEAT", 410, true)
	menu.add_theme_constant_override("separation", 7)
	var heading := menu.get_child(0) as Label
	heading.add_theme_color_override("font_color", UI.ACCENT if won else UI.DANGER)
	var stats := UI.label("%d/%d waves    %d/%d core" % [
		result.cleared, result.length, result.core, result.initial], 16)
	if won:
		heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_victory(menu, result.seed, stats, changes)
	else:
		var record := HBoxContainer.new()
		menu.add_child(record)
		var word := UI.label(result.seed, 24)
		word.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		record.add_child(word)
		record.add_child(UI.label("%d pts" % result.score, 16, UI.WORD))
		menu.add_child(stats)
		menu.add_child(HSeparator.new())
	for id in changes.passives:
		_center(menu, UI.label("Passive   + " + id, 16, UI.ACCENT))
	if not discoveries.is_empty():
		_discoveries(menu, discoveries)
	if not daily.is_empty():
		_center(menu, UI.label("%s  ·  %s" % [
			DailyChallenge.identifier(daily.date, int(daily.ruleset)), ResultShare.designation(daily)], 14, UI.MUTED))
	UI.button(menu, "Next Challenge", new_run).grab_focus()
	var actions := HBoxContainer.new()
	actions.alignment = BoxContainer.ALIGNMENT_CENTER
	menu.add_child(actions)
	UI.button(actions, "Replay Seed" if daily.is_empty() else "Replay as practice", replay)
	UI.button(actions, "Main menu", main_menu)
	var share := ResultCopy.new()
	menu.add_child(share)
	share.setup(result)

static func _center(menu: Container, label: Label) -> void:
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	menu.add_child(label)

static func _victory(menu: VBoxContainer, seed_word: String,
		stats: Label, changes: Progression.Changes) -> void:
	var space := MarginContainer.new()
	for edge in ["top", "bottom"]:
		space.add_theme_constant_override("margin_" + edge, 19)
	menu.add_child(space)
	var mark := VBoxContainer.new()
	mark.custom_minimum_size.x = 258
	_center(mark, UI.label(seed_word, 32, UI.ACCENT))
	if seed_word in changes.mastered:
		_center(mark, UI.label("MASTERED", 16, UI.ACCENT))
	UI.impression(space, mark, UI.ACCENT, true)
	_center(menu, stats)
	var advancement: VBoxContainer
	if changes.level > changes.previous_level:
		menu.add_child(HSeparator.new())
		advancement = VBoxContainer.new()
		menu.add_child(advancement)
		_center(advancement, UI.label("LEVEL %s → %s" % [
			UI.ROMAN[changes.previous_level], UI.ROMAN[changes.level]], 22, UI.WORD))
		_center(advancement, UI.label("%d-letter challenges" % changes.limit, 15))
	if UI.still:
		return
	var impact := menu.create_tween()
	impact.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	impact.tween_property(mark, "scale", Vector2.ONE, 0.2).from(Vector2.ONE * 1.32)
	impact.parallel().tween_property(mark, "modulate:a", 1.0, 0.18).from(0.0)
	if advancement != null:
		advancement.modulate.a = 0
		impact.tween_property(advancement, "modulate:a", 1.0, 0.22).set_delay(0.16)

static func _discoveries(menu: VBoxContainer, discoveries: PackedStringArray) -> void:
	var scroll := ScrollContainer.new()
	var caption := "+%d %s" % [discoveries.size(),
		"discovery" if discoveries.size() == 1 else "discoveries"]
	var toggle := UI.button(menu, caption + "  ▸", Callable())
	toggle.toggle_mode = true
	toggle.toggled.connect(func(open: bool) -> void:
		scroll.visible = open
		toggle.text = caption + ("  ▾" if open else "  ▸"))
	scroll.custom_minimum_size.y = mini(discoveries.size(), 4) * 24
	menu.add_child(scroll)
	scroll.hide()
	scroll.add_child(UI.label("\n".join(discoveries), 14, UI.MUTED))
