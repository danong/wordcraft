extends CenterContainer

signal seed_chosen(word: String)
signal back_requested

const UI := preload("res://src/ui_theme.gd")
const PaperNote := preload("res://src/tutorial_note.gd")
const Passives := preload("res://src/passives.gd")

var _corpus: PlayableCorpus
var _profile: PlayerProfile
var _progress: Progression
var _limit: int
var _rules: CampaignBalance
var _tier := OptionButton.new()
var _entry := LineEdit.new()
var _details := UI.label("", 14, UI.ACCENT)
var _effect := UI.label("", 15, UI.MUTED)
var _begin: Button
var opening := OptionButton.new()
var passive := OptionButton.new()

func setup(corpus: PlayableCorpus, profile: PlayerProfile, previous: String, warning: String,
		developer: CampaignBalance = null, tutorial := false) -> void:
	_corpus = corpus
	_profile = profile
	_progress = Progression.new(profile, corpus)
	_limit = 10 if developer != null else _progress.limit
	_rules = developer if developer != null else CampaignBalance.new()
	var content := UI.menu_panel(self, "New Run", minf(430, get_viewport_rect().size.x - 72))
	var row := HBoxContainer.new()
	content.add_child(row)
	var level := UI.label("DEVELOPER" if developer != null else "LEVEL " + UI.ROMAN[_progress.level], 14, UI.WORD)
	UI.impression(row, level, UI.WORD, false)
	var space := Control.new()
	space.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(space)
	for length in range(3, _limit + 1):
		_tier.add_item("%d letters" % length)
	_tier.select(_limit - 3)
	row.add_child(_tier)
	_tier.item_selected.connect(func(_index: int) -> void: _randomize())
	_entry.placeholder_text = "Seed word"
	_entry.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_entry.select_all_on_focus = true
	_entry.add_theme_font_override("font", UI.DISPLAY)
	_entry.add_theme_font_size_override("font_size", 34)
	_entry.alignment = HORIZONTAL_ALIGNMENT_CENTER
	content.add_child(_entry)
	_details.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var random := UI.button(row, "Random", _randomize)
	random.visible = not tutorial
	content.add_child(_details)
	content.add_child(HSeparator.new())
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 24)
	content.add_child(grid)
	grid.add_theme_constant_override("v_separation", 8)
	for field: Control in [_entry, _tier, opening, passive]:
		for state in ["normal", "disabled", "read_only"]:
			field.add_theme_stylebox_override(state, StyleBoxEmpty.new())
		if field != _entry:
			field.add_theme_font_override("font", UI.FONT)
		UI.ruled(field)
	grid.add_child(UI.label("Opening word", 16))
	grid.add_child(opening)
	opening.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	opening.tooltip_text = "Master a seed to supply letters for challenges of the same length."
	grid.add_child(UI.label("Passive", 16))
	grid.add_child(passive)
	grid.add_child(Control.new())
	_effect.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	grid.add_child(_effect)
	if _rules.wordplay:
		var choices := _progress.unlocked.duplicate()
		if developer != null:
			choices.assign(Passives.BUFFS.keys())
		_options(passive, choices, profile.passive)
		passive.item_selected.connect(_describe)
		_describe(passive.selected)
	else:
		passive.disabled = true
		_effect.text = "Unavailable in this ruleset"
	if not warning.is_empty():
		var notice := UI.label(warning, 14, UI.DANGER)
		notice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		content.add_child(notice)
	if tutorial:
		_entry.editable = false
		_entry.add_theme_color_override("font_uneditable_color", UI.INK)
		_tier.disabled = true
		_options(passive, [CampaignConfig.STANDARD], CampaignConfig.STANDARD)
		passive.disabled = true
		_describe(passive.selected)
		var copy := "Every campaign begins with a seed word. Let's start with HEY."
		content.add_child(PaperNote.new(copy, 300))
	_begin = UI.button(content, "Start", _submit)
	_begin.add_theme_color_override("font_color", UI.ACCENT)
	UI.button(content, "Back", back_requested.emit)
	_entry.text_changed.connect(_validate)
	_entry.text_submitted.connect(func(_value: String) -> void: _submit())
	_entry.text = previous if previous != "" else corpus.random_seed_word(_limit)
	_validate(_entry.text)
	if tutorial:
		_options(opening, [previous], previous)
		_begin.add_theme_font_size_override("font_size", 20)
	_begin.grab_focus()

func popup_visible() -> bool:
	return _tier.get_popup().visible or opening.get_popup().visible or passive.get_popup().visible

func _options(control: OptionButton, values: Array[String], preferred: String) -> void:
	control.clear()
	for value in values:
		control.add_item(value)
	control.select(maxi(0, values.find(preferred)))
	control.disabled = values.size() <= 1

func _describe(index: int) -> void:
	var id := passive.get_item_text(index)
	var pigment: Color = UI.PLATES[id][1]
	for state in ["font_color", "font_disabled_color"]:
		passive.add_theme_color_override(state, pigment)
	_effect.add_theme_color_override("font_color", pigment)
	_effect.text = Passives.buff_entry(id, _rules)[0]

func _validate(raw: String) -> void:
	var word := _corpus.seed_word(raw)
	_begin.disabled = word.is_empty() or word.length() > _limit
	if _begin.disabled:
		opening.clear()
		opening.disabled = true
		show_error("Enter a playable word." if word.is_empty() else "Unlock at level %d." % (word.length() - 2))
		return
	_tier.select(word.length() - 3)
	var preferred: String = _profile.openings.get(str(word.length()), "")
	_options(opening, _progress.openings(word), opening.text if opening.text.length() == word.length() else preferred)
	_details.text = "%d pts  /  %d waves" % [GameSession.score(word), word.length()]
	_details.add_theme_color_override("font_color", UI.ACCENT)

func _randomize() -> void:
	_entry.text = _corpus.random_seed_word(_tier.selected + 3)
	_validate(_entry.text)
	_begin.grab_focus()

func _submit() -> void:
	if not _begin.disabled:
		seed_chosen.emit(_entry.text)

func show_error(message: String) -> void:
	_details.text = message
	_details.add_theme_color_override("font_color", UI.DANGER)
