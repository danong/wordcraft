extends CenterContainer

signal back_requested
signal changed

const UI := preload("res://src/ui_theme.gd")

var speed: OptionButton

func setup(settings: ApplicationSettings, reset := Callable(), replay := Callable()) -> void:
	var content := UI.menu_panel(self, "Settings")
	var speed_label := UI.label("Default gameplay speed", 14, UI.MUTED)
	content.add_child(speed_label)
	speed = OptionButton.new()
	speed.add_item("×1", ApplicationSettings.Speed.NORMAL)
	speed.add_item("×2", ApplicationSettings.Speed.DOUBLE)
	speed.add_item("×4", ApplicationSettings.Speed.QUADRUPLE)
	speed.select(speed.get_item_index(settings.speed))
	speed.item_selected.connect(func(index: int) -> void:
		settings.speed = speed.get_item_id(index) as ApplicationSettings.Speed
		changed.emit()
	)
	content.add_child(speed)
	if replay.is_valid():
		UI.button(content, "Replay tutorial", replay)
	if reset.is_valid():
		UI.button(content, "Reset profile", reset)
	UI.button(content, "Back", back_requested.emit)
	speed.grab_focus()
