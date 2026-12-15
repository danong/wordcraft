class_name DictionaryScreen
extends CenterContainer

const UI := preload("res://src/ui_theme.gd")
const PAGE_SIZE := 24

var _progress: Progression
var tabs := TabContainer.new()
var _profile: PlayerProfile
var _knowledge: WordKnowledge
var _corpus: PlayableCorpus
var _search := LineEdit.new()
var _role := OptionButton.new()
var _effect := OptionButton.new()
var _sort := OptionButton.new()
var _rows := ItemList.new()
var _headword := UI.label("", 21)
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
	_progress = Progression.new(profile, corpus)
	var panel := UI.menu_panel(self, "Collection", minf(710, get_viewport_rect().size.x - 70))
	tabs.custom_minimum_size.y = clampf(get_viewport_rect().size.y - 220, 370, 530)
	var folder := UI.stock()
	folder.bg_color = Color("#f9f3e3")
	folder.set_content_margin_all(16)
	tabs.add_theme_stylebox_override("panel", folder)
	var bar := tabs.get_tab_bar()
	bar.add_theme_font_override("font", UI.DISPLAY)
	bar.add_theme_constant_override("h_separation", 6)
	for state in ["tab_selected", "tab_unselected", "tab_hovered"]:
		var tab := UI.style(folder.bg_color if state == "tab_selected" else Color("#dfc999"), Color("#b69f72"))
		tab.corner_radius_top_left = 9
		tab.corner_radius_top_right = 9
		tab.content_margin_left = 18
		tab.content_margin_right = 18
		tab.content_margin_top = 9
		tab.content_margin_bottom = 8
		tab.border_width_bottom = 0 if state == "tab_selected" else 3
		bar.add_theme_stylebox_override(state, tab)
		tabs.add_theme_stylebox_override(state, tab)
	_rows.add_theme_font_override("font", UI.BOOK)
	_rows.add_theme_stylebox_override("panel", UI.style(folder.bg_color, folder.bg_color))
	_rows.add_theme_stylebox_override("selected", UI.wash(0.2))
	_rows.add_theme_stylebox_override("selected_focus", UI.wash(0.3))
	_rows.add_theme_color_override("font_selected_color", UI.INK)
	_rows.add_theme_constant_override("v_separation", 6)
	tabs.add_theme_color_override("font_selected_color", UI.ACCENT)
	panel.add_child(tabs)
	var menu := _tab("Dictionary")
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
	_rows.custom_minimum_size = Vector2(186, clampf(get_viewport_rect().size.y - 435, 110, 305))
	body.add_child(_rows)
	var entry := VBoxContainer.new()
	entry.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 14)
	body.add_child(VSeparator.new())
	body.add_child(entry)
	_details.add_theme_font_override("normal_font", UI.BOOK)
	entry.add_child(_headword)
	_details.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_details.selection_enabled = true
	entry.add_child(_details)
	_rows.item_selected.connect(_select)
	var pages := HBoxContainer.new()
	pages.alignment = BoxContainer.ALIGNMENT_CENTER
	menu.add_child(pages)
	_previous = UI.button(pages, "Previous", func() -> void: _page -= 1; _show_page())
	pages.add_child(_page_label)
	_next = UI.button(pages, "Next", func() -> void: _page += 1; _show_page())
	_mastery(_tab("Mastery"))
	_passives(_tab("Passives"))
	UI.button(panel, "Back", back)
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
	if _knowledge.knows(word, WordKnowledge.Role.UPGRADE) or _knowledge.knows(word, WordKnowledge.Role.BOARD):
		var upgrade := _corpus.upgrade_for(word, false)
		var effects := PackedStringArray()
		for effect: String in upgrade.effect_factors:
			effects.append(effect)
		for behavior: GameplayBehavior in upgrade.added_behaviors:
			_add_tags(effects, behavior)
		for key: String in upgrade.modifiers:
			effects.append(key)
		if upgrade.power_bonus != 0: effects.append("power")
		if upgrade.piercing: effects.append("pierce")
		if _knowledge.knows(word, WordKnowledge.Role.UPGRADE):
			tags.upgrade = effects
		if _knowledge.knows(word, WordKnowledge.Role.BOARD):
			tags.board = effects
	return tags

func _add_tags(tags: PackedStringArray, behavior: GameplayBehavior) -> void:
	if behavior == null:
		return
	tags.append_array(PackedStringArray(behavior.effects))
	if behavior.piercing:
		tags.append("pierce")
	if behavior.overrides.critical > 0.0:
		tags.append("critical")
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
		_headword.hide()
		_details.text = "Build towers, install upgrades, or form board words to fill your Dictionary." if _profile.discoveries.is_empty() else "No matching discoveries."

func _select(index: int) -> void:
	var word := _matches[_page * PAGE_SIZE + index]
	var definition := _corpus.definition_for(word, false)
	_headword.text = "%s  ·  %d pts" % [word, GameSession.score(word)]
	_headword.show()
	var lines := PackedStringArray()
	var labels := PackedStringArray()
	for role: WordKnowledge.Role in WordKnowledge.Role.values():
		if _knowledge.knows(word, role):
			labels.append(PlayerProfile.ROLES[WordKnowledge.ROLE_KEYS[role]])
	if word in _progress.mastered:
		labels.append("Mastered")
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
			lines.append("25% of this contribution per member")
			lines.append_array(MechanicPresentation.upgrade_lines(_corpus.upgrade_for(word, false)))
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

func _tab(title: String) -> VBoxContainer:
	var body := VBoxContainer.new()
	body.name = title
	body.add_theme_constant_override("separation", 10)
	tabs.add_child(body)
	return body

func _mastery(body: VBoxContainer) -> void:
	body.add_child(UI.label("Win a campaign to master its seed. Equip it at the same length.", 15, UI.MUTED))
	var list := RichTextLabel.new()
	list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(list)
	for length in range(3, 11):
		var words := PackedStringArray()
		for word in _progress.mastered:
			if word.length() == length:
				words.append(word)
		list.push_color(UI.WORD if length <= _progress.limit else UI.MUTED)
		list.add_text("%02d letters   " % length)
		list.pop()
		if not words.is_empty():
			list.add_text(" · ".join(words))
		elif length > _progress.limit:
			list.add_text("Win a %d-letter campaign" % (length - 1))
		else:
			list.add_text("No mastered words")
		list.newline()
		list.newline()

func _passives(body: VBoxContainer) -> void:
	body.add_child(UI.label("Equip one passive per campaign.", 15, UI.MUTED))
	for id: String in Progression.REQUIREMENTS:
		var row := HBoxContainer.new()
		body.add_child(row)
		var owned := id in _progress.unlocked
		var title := UI.label(id, 17, UI.ACCENT if owned else UI.INK)
		title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(title)
		row.add_child(UI.label(("Unlocked   " if owned else "Locked   ") + _progress.requirement(id), 14, UI.MUTED))
		body.add_child(UI.label(GameSession.Passives.BUFFS[id][0], 15, UI.MUTED))
