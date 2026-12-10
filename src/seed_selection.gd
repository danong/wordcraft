extends CenterContainer

signal seed_chosen(word: String)

const UI := preload("res://src/ui_theme.gd")
const LevelGenerator := preload("res://src/level_generator.gd")
const WordRules := preload("res://src/word_rules.gd")

var _corpus: PlayableCorpus
var _entry: LineEdit
var _details: Label
var _begin: Button

func setup(corpus: PlayableCorpus, previous: String, feedback: String) -> void:
	_corpus = corpus
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel := PanelContainer.new()
	var style := UI.style(UI.SURFACE, UI.LINE)
	style.content_margin_left = 24
	style.content_margin_right = 24
	style.content_margin_top = 20
	style.content_margin_bottom = 20
	panel.add_theme_stylebox_override("panel", style)
	add_child(panel)
	var content := VBoxContainer.new()
	content.custom_minimum_size.x = 384
	content.add_theme_constant_override("separation", 12)
	panel.add_child(content)
	content.add_child(UI.label("wordcraft", 32))
	content.add_child(HSeparator.new())
	content.add_child(UI.label("Campaign seed", 15, UI.MUTED))
	_entry = LineEdit.new()
	_entry.placeholder_text = "Enter a word"
	_entry.custom_minimum_size.y = 38
	_entry.add_theme_font_size_override("font_size", 19)
	_entry.add_theme_stylebox_override("normal", UI.style(UI.BG, UI.LINE))
	_entry.add_theme_stylebox_override("focus", UI.style(Color.TRANSPARENT, UI.TRACK))
	_entry.text = previous
	content.add_child(_entry)
	_details = UI.label("", 14, UI.MUTED)
	content.add_child(_details)
	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 8)
	content.add_child(actions)
	var random := Button.new()
	random.text = "Random word"
	random.disabled = not corpus.corpus_ready
	random.pressed.connect(_randomize)
	actions.add_child(random)
	_begin = Button.new()
	_begin.text = "Begin"
	_begin.add_theme_color_override("font_color", UI.ACCENT)
	_begin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	actions.add_child(_begin)
	_begin.pressed.connect(_submit)
	_entry.text_changed.connect(_validate)
	_entry.text_submitted.connect(func(_value: String) -> void: _submit())
	_validate(_entry.text)
	if not feedback.is_empty():
		_details.text = feedback
		_details.add_theme_color_override("font_color", UI.DANGER)
	_entry.grab_focus()
	_entry.select_all()

func _validate(raw: String) -> void:
	var word := _corpus.seed_word(raw)
	_begin.disabled = word.is_empty()
	var message := "3–10 letters from the dictionary"
	var tint := UI.MUTED
	if not _corpus.corpus_ready:
		message = "The playable corpus failed to load."
		tint = UI.DANGER
	elif not word.is_empty():
		message = "%d letters  /  %d pts  /  %d waves" % [word.length(), WordRules.score(word), LevelGenerator.wave_count(word)]
		tint = UI.ACCENT
	elif not raw.strip_edges().is_empty():
		message = "Enter 3–10 ASCII letters." if WordRules.normalize(raw).is_empty() or raw.strip_edges().length() > LevelDefinition.STARTING_RACK_CAPACITY else "Word is outside the playable dictionary."
		tint = UI.DANGER
	_details.text = message
	_details.add_theme_color_override("font_color", tint)

func _randomize() -> void:
	_entry.text = _corpus.random_seed_word()
	_validate(_entry.text)
	_entry.grab_focus()
	_entry.select_all()

func _submit() -> void:
	var word := _corpus.seed_word(_entry.text)
	if not word.is_empty():
		seed_chosen.emit(word)
