extends RefCounted

const UI := preload("res://src/ui_theme.gd")

static func populate(content: Control, result: Dictionary, discoveries: PackedStringArray,
		replay: Callable, new_run: Callable, main_menu: Callable, changes: PackedStringArray) -> void:
	var daily: Dictionary = result.get("daily", {})
	var won: bool = result.result == "won"
	var menu := UI.menu_panel(content, "VICTORY" if won else "DEFEAT")
	menu.add_child(UI.label("%d / %d waves  ·  %d / %d core" % [
		result.cleared, result.length, result.core, result.initial], 14, UI.MUTED))
	for change in changes:
		menu.add_child(UI.label(change, 16, UI.ACCENT))
	if not discoveries.is_empty():
		menu.add_child(HSeparator.new())
		menu.add_child(UI.label("Discovered this attempt", 17))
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
