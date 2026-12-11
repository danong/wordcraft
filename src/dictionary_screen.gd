class_name DictionaryScreen
extends CenterContainer

const UI := preload("res://src/ui_theme.gd")
const BoardWords := preload("res://src/board_words.gd")
const PAGE_SIZE := 24

var _profile: PlayerProfile
var _knowledge: WordKnowledge
var _corpus: PlayableCorpus
var _search := LineEdit.new()
var _role := OptionButton.new()
var _effect := OptionButton.new()
var _sort := OptionButton.new()
var _rows := ItemList.new()
var _details := RichTextLabel.new()
var _page_label := Label.new()
var _previous: Button
var _next: Button
var _page := 0
var _matches: Array[String] = []
var _tags: Dictionary = {}

func populate(profile: PlayerProfile, corpus: PlayableCorpus, back: Callable) -> void:
	_profile = profile
	_knowledge = WordKnowledge.new(profile)
	_corpus = corpus
	var menu := UI.menu_panel(self, "Dictionary", minf(710, get_viewport_rect().size.x - 70))
	var counts := profile.counts()
	var eligible := 0
	var max_length := PlayableCorpus.MAX_INDEX_LENGTH
	for word: String in corpus.dictionary:
		if word.length() >= 3 and word.length() <= max_length:
			eligible += 1
	menu.add_child(UI.label("%d / %d words  ·  %d tower  ·  %d upgrade  ·  %d board" % [
		profile.discoveries.size(), eligible, counts.tower, counts.upgrade, counts.board], 14, UI.MUTED))
	_search.placeholder_text = "Search discovered words"
	menu.add_child(_search)
	var filters := HBoxContainer.new()
	menu.add_child(filters)
	var all_effects := {}
	for word: String in profile.discoveries:
		_tags[word] = _effect_tags(word)
		for role: String in _tags[word]:
			for effect: String in _tags[word][role]:
				all_effects[effect] = true
	_role.add_item("All roles")
	for label: String in PlayerProfile.ROLES.values():
		_role.add_item(label)
	_effect.add_item("All effects")
	var effects := all_effects.keys()
	effects.sort()
	for effect: String in effects:
		_effect.add_item(effect.replace("_", " ").capitalize())
		_effect.set_item_metadata(_effect.item_count - 1, effect)
	_sort.add_item("A–Z")
	_sort.add_item("Highest score")
	for option: OptionButton in [_role, _effect, _sort]:
		filters.add_child(option)
		option.item_selected.connect(func(_index: int) -> void: _refresh())
	_search.text_changed.connect(func(_query: String) -> void: _refresh())
	var body := HBoxContainer.new()
	menu.add_child(body)
	_rows.custom_minimum_size = Vector2(170, clampf(get_viewport_rect().size.y - 330, 120, 350))
	body.add_child(_rows)
	_details.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_details.selection_enabled = true
	body.add_child(_details)
	_rows.item_selected.connect(_select)
	var pages := HBoxContainer.new()
	menu.add_child(pages)
	_previous = UI.button(pages, "Previous", func() -> void: _page -= 1; _show_page())
	pages.add_child(_page_label)
	_next = UI.button(pages, "Next", func() -> void: _page += 1; _show_page())
	UI.button(menu, "Back", back)
	_refresh()
	_search.grab_focus()

func popup_visible() -> bool:
	return _role.get_popup().visible or _effect.get_popup().visible or _sort.get_popup().visible

func _effect_tags(word: String) -> Dictionary:
	var tags := {}
	var definition := _corpus.definition_for(word, false)
	if definition == null:
		return tags
	if _knowledge.knows(word, WordKnowledge.Role.TOWER):
		var tower := PackedStringArray()
		for behavior: GameplayBehavior in definition.behaviors:
			_add_tags(tower, behavior)
		tags.tower = tower
	if _knowledge.knows(word, WordKnowledge.Role.UPGRADE):
		var upgrade := _corpus.upgrade_for(word, false)
		var effects := PackedStringArray(upgrade.added_effects)
		for effect: String in upgrade.effect_factors:
			effects.append(effect)
		for behavior: GameplayBehavior in upgrade.added_behaviors + [upgrade.added_behavior, upgrade.projectile_impact]:
			_add_tags(effects, behavior)
		for key: String in upgrade.modifiers:
			effects.append(key)
		if upgrade.power_bonus != 0: effects.append("power")
		if upgrade.behavior_rate_bonus != 0: effects.append("interval")
		if upgrade.area_bonus != 0: effects.append("radius")
		if upgrade.piercing: effects.append("pierce")
		tags.upgrade = effects
	if _knowledge.knows(word, WordKnowledge.Role.BOARD):
		tags.board = PackedStringArray([BoardWords.bonus_key(definition)])
	return tags

func _add_tags(tags: PackedStringArray, behavior: GameplayBehavior) -> void:
	if behavior == null:
		return
	tags.append_array(PackedStringArray(behavior.effects))
	if behavior.modifier != "":
		tags.append(behavior.modifier)
	if behavior.overrides.critical > 0.0:
		tags.append("critical")
	_add_tags(tags, behavior.secondary)

func _refresh() -> void:
	_page = 0
	_matches.clear()
	var query := _search.text.strip_edges().to_upper()
	var role: String = "" if _role.selected == 0 else PlayerProfile.ROLES.keys()[_role.selected - 1]
	var effect: String = "" if _effect.selected == 0 else _effect.get_item_metadata(_effect.selected)
	for word: String in _profile.discoveries:
		if not query.is_empty() and not word.contains(query):
			continue
		if not role.is_empty() and not _profile.discoveries[word].has(role):
			continue
		if not effect.is_empty() and not _matches_effect(word, role, effect):
			continue
		_matches.append(word)
	_matches.sort_custom(func(a: String, b: String) -> bool:
		var left := GameSession.score(a)
		var right := GameSession.score(b)
		return left > right if _sort.selected == 1 and left != right else a < b)
	_show_page()

func _matches_effect(word: String, role: String, effect: String) -> bool:
	for key: String in _tags[word]:
		if (role.is_empty() or key == role) and effect in _tags[word][key]:
			return true
	return false

func _show_page() -> void:
	_rows.clear()
	for word: String in _matches.slice(_page * PAGE_SIZE, (_page + 1) * PAGE_SIZE):
		_rows.add_item("%s  %d" % [word, GameSession.score(word)])
	var pages := ceili(float(_matches.size()) / PAGE_SIZE)
	_page_label.text = "%d / %d" % [_page + 1, maxi(1, pages)]
	_previous.disabled = _page == 0
	_next.disabled = _page + 1 >= pages
	if _rows.item_count > 0:
		_rows.select(0)
		_select(0)
	else:
		_details.text = "Build towers, install upgrades, or form board words to fill your Dictionary." if _profile.discoveries.is_empty() else "No matching discoveries."

func _select(index: int) -> void:
	var word := _matches[_page * PAGE_SIZE + index]
	var definition := _corpus.definition_for(word, false)
	var lines := PackedStringArray(["%s  ·  %d pts" % [word, GameSession.score(word)]])
	var labels := PackedStringArray()
	for role: WordKnowledge.Role in WordKnowledge.Role.values():
		if _knowledge.knows(word, role):
			labels.append(PlayerProfile.ROLES[WordKnowledge.ROLE_KEYS[role]])
	lines.append(" · ".join(labels))
	if definition != null:
		lines.append_array(_knowledge.lexical_definitions(definition.entry))
		if _knowledge.knows(word, WordKnowledge.Role.TOWER):
			lines.append("\nTower")
			var configuration := TowerConfiguration.resolve(definition, {})
			for behavior: ResolvedBehavior in configuration.behaviors:
				_append_behavior(lines, behavior)
		if _knowledge.knows(word, WordKnowledge.Role.UPGRADE):
			lines.append("\nUpgrade")
			lines.append_array(MechanicPresentation.upgrade_lines(_corpus.upgrade_for(word, false)))
		if _knowledge.knows(word, WordKnowledge.Role.BOARD):
			lines.append("\nBoard word")
			lines.append(BoardWords.bonus_description(BoardWords.bonus_key(definition)))
	_details.text = "\n".join(lines)
	_details.scroll_to_line(0)

func _append_behavior(lines: PackedStringArray, behavior: ResolvedBehavior) -> void:
	lines.append(MechanicPresentation.behavior_title(behavior))
	var rows := MechanicPresentation.rows(behavior)
	for id: String in rows:
		var row: Array = rows[id]
		lines.append("  %s  %s" % [row[3], row[0]])
	for secondary: ResolvedBehavior in behavior.secondaries:
		_append_behavior(lines, secondary)
