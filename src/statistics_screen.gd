class_name StatisticsScreen
extends CenterContainer

const UI := preload("res://src/ui_theme.gd")

func populate(profile: PlayerProfile, back: Callable, reset: Callable) -> void:
	var menu := UI.menu_panel(self, "Statistics", 400)
	var stats := profile.statistics()
	var ledger := HBoxContainer.new()
	menu.add_child(ledger)
	var figures := [stats.completed, stats.wins, stats.defeats]
	for i in figures.size():
		if i > 0:
			ledger.add_child(VSeparator.new())
		var column := VBoxContainer.new()
		column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		ledger.add_child(column)
		column.add_child(UI.label(["Completed", "Won", "Lost"][i], 15, UI.MUTED))
		column.add_child(UI.label(str(figures[i]), 28, [UI.INK, UI.ACCENT, UI.DANGER][i]))
	menu.add_child(HSeparator.new())
	menu.add_child(UI.label("Win rate  %s" % ("—" if stats.completed == 0 else "%.0f%%" % (stats.win_rate * 100.0)), 15))
	if not stats.best.is_empty():
		menu.add_child(UI.label("Highest-scoring win  %s (%d pts)" % [stats.best.seed, stats.best.score], 15))
		menu.add_child(UI.label("Longest win  %s (%d waves)" % [stats.longest.seed, stats.longest.length], 15))
	var counts := profile.counts()
	menu.add_child(UI.label("%d unique words" % profile.discoveries.size(), 16))
	menu.add_child(UI.label("%d tower  ·  %d board  ·  %d secrets" % [counts.tower, counts.board, profile.secrets.size()], 14, UI.MUTED))
	menu.add_child(HSeparator.new())
	menu.add_child(UI.label("Recent campaigns", 18))
	var recent := profile.recent()
	if recent.is_empty():
		menu.add_child(UI.label("No completed campaigns yet.", 14, UI.MUTED))
	else:
		var scroll := ScrollContainer.new()
		scroll.custom_minimum_size.y = mini(recent.size(), 5) * 49
		menu.add_child(scroll)
		var rows := VBoxContainer.new()
		rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		rows.add_theme_constant_override("separation", 7)
		scroll.add_child(rows)
		for record: Dictionary in recent.slice(0, 10):
			var date := Time.get_date_string_from_unix_time(int(record.at))
			var line := HBoxContainer.new()
			rows.add_child(line)
			UI.ruled(line, 3)
			var data := VBoxContainer.new()
			data.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			line.add_child(data)
			data.add_child(UI.label("%s  ·  %s" % [date, record.seed], 14))
			var imprint := Control.new()
			imprint.custom_minimum_size = Vector2(122, 42)
			line.add_child(imprint)
			var won: bool = record.result == "won"
			UI.stamp(imprint, "Victory" if won else "Defeat", UI.ACCENT if won else UI.DANGER, false)
			var daily: Dictionary = record.get("daily", {})
			var mode := "" if daily.is_empty() else "  ·  Daily %s" % ResultShare.designation(daily).to_lower()
			var detail := UI.label("%d/%d waves  ·  %d/%d core%s" % [
				record.cleared, record.length, record.core, record.initial, mode], 13, UI.MUTED)
			detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			data.add_child(detail)
	if reset.is_valid():
		UI.button(menu, "Reset profile…", reset)
	UI.button(menu, "Back", back).grab_focus()
