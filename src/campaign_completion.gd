extends RefCounted

const UI := preload("res://src/ui_theme.gd")

static func populate(content: Control, result: Dictionary, discoveries: PackedStringArray,
		replay: Callable, new_run: Callable, main_menu: Callable, changes: PackedStringArray) -> void:
	var daily: Dictionary = result.get("daily", {})
	var won: bool = result.result == "won"
	var menu := UI.menu_panel(content, "VICTORY" if won else "DEFEAT", 390)
	var heading := menu.get_child(0) as Label
	heading.add_theme_color_override("font_color", UI.ACCENT if won else UI.DANGER)
	var seed_title := UI.label(result.seed, 28)
	seed_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	menu.add_child(seed_title)
	menu.add_child(HSeparator.new())
	if won:
		UI.stamp(heading, result.seed, UI.ACCENT)
		seed_title.hide()
	menu.add_child(UI.label("%d / %d waves  ·  %d / %d core" % [
		result.cleared, result.length, result.core, result.initial], 14, UI.MUTED))
	for change in changes:
		menu.add_child(UI.label(change, 16, UI.ACCENT))
	if not discoveries.is_empty():
		menu.add_child(HSeparator.new())
		var discoveries_heading := UI.label("Discoveries", 17)
		menu.add_child(discoveries_heading)
		UI.stamp(discoveries_heading, "+ %d" % discoveries.size(), UI.WORD)
		var scroll := ScrollContainer.new()
		scroll.custom_minimum_size.y = mini(discoveries.size(), 4) * 24
		menu.add_child(scroll)
		scroll.add_child(UI.label("\n".join(discoveries), 14, UI.MUTED))
	if not daily.is_empty():
		menu.add_child(UI.label("%s  ·  %s" % [DailyChallenge.identifier(daily.date, int(daily.ruleset)), ResultShare.designation(daily)], 14, UI.MUTED))
	var share := ResultCopy.new()
	menu.add_child(share)
	share.setup(result)
	UI.button(menu, "Next Challenge", new_run).grab_focus()
	UI.button(menu, "Replay Seed" if daily.is_empty() else "Replay as practice", replay)
	UI.button(menu, "Main menu", main_menu)
