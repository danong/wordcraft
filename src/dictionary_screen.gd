class_name DictionaryScreen
extends CenterContainer

const Ink := preload("res://src/presentation/ink.gd")

const UI := preload("res://src/ui_theme.gd")
const PAGE_SIZE := 24

var elemental: GameSession.ElementRules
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
	var panel := VBoxContainer.new()
	add_child(panel)
	panel.custom_minimum_size.x = minf(950, get_viewport_rect().size.x - 100)
	panel.add_theme_constant_override("separation", 18)
	var heading := UI.label("Collection", 34)
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	panel.add_child(heading)
	tabs.custom_minimum_size.y = clampf(get_viewport_rect().size.y - 220, 530, 680)
	var paper := UI.stock()
	paper.set_content_margin_all(32)
	paper.border_width_bottom = 3
	tabs.add_theme_stylebox_override("panel", paper)
	tabs.tab_alignment = TabBar.ALIGNMENT_CENTER
	var bar := tabs.get_tab_bar()
	for state in ["tab_selected", "tab_unselected", "tab_hovered"]:
		var tab := UI.style(UI.SURFACE if state == "tab_hovered" else UI.BG, UI.LINE)
		tab.set_border_width_all(0)
		tab.content_margin_left = 10 if UI.phone else 24
		tab.content_margin_right = 10 if UI.phone else 24
		tab.content_margin_top = 10
		tab.content_margin_bottom = 10
		tab.border_width_top = 1
		tab.border_width_left = 1
		tab.border_width_right = 1
		if state == "tab_selected":
			tab.bg_color = UI.SURFACE
			tab.border_width_top = 3
			tab.border_color = UI.ACCENT
		bar.add_theme_stylebox_override(state, tab)
		tabs.add_theme_stylebox_override(state, tab)
	_rows.add_theme_font_override("font", UI.BOOK)
	_rows.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	_rows.add_theme_stylebox_override("selected", UI.wash(0.2))
	_rows.add_theme_stylebox_override("selected_focus", UI.wash(0.3))
	_rows.add_theme_color_override("font_selected_color", UI.INK)
	_rows.add_theme_constant_override("v_separation", 28 if UI.phone else 6)
	tabs.add_theme_color_override("font_selected_color", UI.ACCENT)
	panel.add_child(tabs)
	var menu := _tab("Dictionary")
	var spread := BoxContainer.new()
	spread.size_flags_vertical = Control.SIZE_EXPAND_FILL
	spread.add_theme_constant_override("separation", 34)
	menu.add_child(spread)
	var index := VBoxContainer.new()
	index.custom_minimum_size.x = 384
	index.add_theme_constant_override("separation", 14)
	spread.add_child(index)
	index.add_child(UI.label("Index" if profile.discoveries.is_empty() else "Index   ·   %d" % profile.discoveries.size(), 19, UI.WORD))
	_search.placeholder_text = "Find a word"
	index.add_child(_search)
	var filters := HBoxContainer.new()
	index.add_child(filters)
	var all_effects := {}
	if elemental:
		for shape: String in GameSession.ElementRules.SPELLING:
			var count := int(profile.placements.get(shape, 0))
			var detail := str(count) + "/50"
			if count >= 50:
				detail = GameSession.ElementRules.SPELLING[shape]
			index.add_child(UI.label(shape.capitalize() + " · " + detail, 13, UI.MUTED))
	for word: String in profile.discoveries:
		_tags[word] = _effect_tags(word)
		for role: String in _tags[word]:
			for effect: String in _tags[word][role]:
				all_effects[effect] = true
	_role.add_item("All roles")
	for label: String in PlayerProfile.ROLES.values():
		_role.add_item(label)
	if elemental:
		_role.set_item_disabled(2, true)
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
	_rows.size_flags_vertical = Control.SIZE_EXPAND_FILL
	index.add_child(_rows)
	var fold := Control.new()
	spread.add_child(fold)
	fold.draw.connect(func() -> void:
		for x in range(-24, 25):
			var density := pow(1.0 - absf(x) / 25.0, 3.0)
			fold.draw_rect(Rect2(x, -31, 1, fold.size.y + 62), Color(UI.WORD, density * (0.16 if x < 0 else 0.07))))
	var entry := VBoxContainer.new()
	entry.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	entry.size_flags_vertical = Control.SIZE_EXPAND_FILL
	entry.add_theme_constant_override("separation", 16)
	spread.add_child(entry)
	_headword.add_theme_font_size_override("font_size", 28)
	_details.add_theme_font_size_override("normal_font_size", 17)
	_details.add_theme_constant_override("line_separation", 5)
	_details.add_theme_font_override("normal_font", UI.BOOK)
	entry.add_child(_headword)
	entry.add_child(HSeparator.new())
	_details.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_details.selection_enabled = true
	entry.add_child(_details)
	_rows.item_selected.connect(_select)
	var pages := HBoxContainer.new()
	pages.alignment = BoxContainer.ALIGNMENT_CENTER
	index.add_child(pages)
	_previous = UI.button(pages, "Previous", func() -> void: _page -= 1; _show_page())
	pages.add_child(_page_label)
	_next = UI.button(pages, "Next", func() -> void: _page += 1; _show_page())
	_mastery(_tab("Mastery"))
	_passives(_tab("Passives"))
	_reactions(_tab("Reactions"))
	if UI.phone:
		_install_layout(panel, spread, index, fold)
	UI.button(panel, "Back", back).size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_refresh()
	_search.grab_focus()

func _reactions(body: VBoxContainer) -> void:
	body.add_child(UI.label("%d / %d" % [_profile.reactions.size(), Ink.PLATES.size()], 16, UI.WORD))
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(list)
	for key: String in Ink.PLATES:
		var row := HBoxContainer.new()
		list.add_child(row)
		var art := Control.new()
		art.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		art.custom_minimum_size = Vector2(86,80)
		row.add_child(art)
		if not _profile.reactions.has(key):
			art.draw.connect(func() -> void: art.draw_arc(Vector2(43,40),23,0,TAU,36,UI.GRID,1,true))
			continue
		art.draw.connect(func() -> void: Ink.reaction(art, Vector2(43,42),26,key,0.48))
		var info := VBoxContainer.new()
		row.add_child(info)
		var plate: Array = Ink.PLATES[key]
		info.add_child(UI.label(key.capitalize(),20,Ink.color(plate[0])))
		info.add_child(UI.label(plate[1],15,UI.INK))
		info.add_child(UI.label(plate[2],14,UI.MUTED))

func popup_visible() -> bool:
	return _role.get_popup().visible or _effect.get_popup().visible or _sort.get_popup().visible

func _effect_tags(word: String) -> Dictionary:
	var tags := {}
	if elemental:
		var identity := elemental.identity(word)
		for role: String in ["tower", "board"]:
			if _profile.discoveries[word].has(role):
				tags[role] = [identity.element, identity.delivery]
		return tags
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
		_rows.add_item(word.capitalize())
	var pages := ceili(float(_matches.size()) / PAGE_SIZE)
	_page_label.get_parent().visible = pages > 1
	_page_label.text = "%d / %d" % [_page + 1, maxi(1, pages)]
	_previous.disabled = _page == 0
	_next.disabled = _page + 1 >= pages
	if _rows.item_count > 0:
		_rows.select(0)
		_select(0)
	else:
		_headword.hide()
		_details.text = "No discoveries" if _profile.discoveries.is_empty() else "No matching discoveries."

func _select(index: int) -> void:
	var word := _matches[_page * PAGE_SIZE + index]
	var definition := _corpus.definition_for(word, false)
	_headword.text = word.capitalize()
	_headword.show()
	var pigments: Dictionary[int, Color] = {}
	var lines := PackedStringArray()
	var labels := PackedStringArray()
	for role: WordKnowledge.Role in WordKnowledge.Role.values():
		if _knowledge.knows(word, role) and (not elemental or role != WordKnowledge.Role.UPGRADE):
			labels.append(PlayerProfile.ROLES[WordKnowledge.ROLE_KEYS[role]])
	if word in _progress.mastered:
		labels.append("Mastered")
	lines.append("%d pts   ·   " % GameSession.score(word) + " · ".join(labels))
	if elemental:
		var identity := elemental.identity(word)
		if _knowledge.knows(word, WordKnowledge.Role.TOWER):
			var element := GameSession.ElementRules.affinity_label(identity.element, identity.affinity)
			lines.append(element + " · " + identity.delivery.capitalize())
		if _knowledge.knows(word, WordKnowledge.Role.BOARD):
			lines.append("Board · %s · +%.2f" % [
				GameSession.ElementRules.affinity_label(identity.element, identity.affinity),
				identity.score * 0.25])
		if GameSession.ElementRules.definitions.has(word):
			lines.append(GameSession.ElementRules.definitions[word])
		if _knowledge.knows(word, WordKnowledge.Role.TOWER) and GameSession.ElementRules.reasons.has(word):
			lines.append(GameSession.ElementRules.reasons[word])
	elif definition != null:
		lines.append_array(_knowledge.lexical_definitions(definition.entry))
		if _knowledge.knows(word, WordKnowledge.Role.TOWER):
			lines.append("\nTower")
			var configuration := TowerConfiguration.resolve(definition, {})
			for behavior: ResolvedBehavior in configuration.behaviors:
				_append_behavior(lines, behavior, pigments)
		if _knowledge.knows(word, WordKnowledge.Role.UPGRADE):
			lines.append("\nUpgrade")
			lines.append_array(MechanicPresentation.upgrade_lines(_corpus.upgrade_for(word, false)))
		if _knowledge.knows(word, WordKnowledge.Role.BOARD):
			lines.append("\nBoard word")
			lines.append("25% of this contribution per member")
			lines.append_array(MechanicPresentation.upgrade_lines(_corpus.upgrade_for(word, false)))
	_details.clear()
	for i in lines.size():
		var line := lines[i]
		if pigments.has(i):
			_details.push_bgcolor(Color(pigments[i], 0.22))
		if line.begins_with("\n"):
			_details.push_font(UI.DISPLAY)
			_details.push_color(UI.ACCENT)
		_details.add_text(line)
		if pigments.has(i):
			_details.pop()
		_details.add_text("\n")
		if line.begins_with("\n"):
			_details.pop()
			_details.pop()
	_details.scroll_to_line(0)

func _append_behavior(lines: PackedStringArray, behavior: ResolvedBehavior,
		pigments: Dictionary[int, Color]) -> void:
	pigments[lines.size()] = UI.behavior_color(behavior.behavior)
	lines.append(MechanicPresentation.behavior_title(behavior))
	var rows := MechanicPresentation.rows(behavior)
	for id: String in rows:
		var row: Array = rows[id]
		lines.append("  %s  %s" % [row[3], row[0]])
	for secondary: ResolvedBehavior in behavior.secondaries:
		_append_behavior(lines, secondary, pigments)

func _tab(title: String) -> VBoxContainer:
	var body := VBoxContainer.new()
	body.name = title
	body.add_theme_constant_override("separation", 10)
	tabs.add_child(body)
	return body

func _mastery(body: VBoxContainer) -> void:
	var wins := {}
	for record in _profile.recent():
		if record.result == "won" and record.get("daily", {}).is_empty() \
				and record.seed.length() == record.length:
			if not wins.has(record.seed):
				wins[record.seed] = record
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(scroll)
	var ledger := VBoxContainer.new()
	ledger.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ledger.add_theme_constant_override("separation", 6)
	scroll.add_child(ledger)
	_record_row(ledger, "LENGTH", "WORD", "SCORE", "CORE")
	for length in range(3, 11):
		var group := "%d letters" % length
		for word in _progress.mastered:
			if word.length() == length:
				var win: Dictionary = wins[word]
				_record_row(ledger, group, word, "%d" % win.score, "%d/%d" % [win.core, win.initial], true)
				group = ""
		if not group.is_empty():
			var prompt := "Win with %d letters" % (length - 1) if length > _progress.limit else "—"
			_record_row(ledger, group, prompt, "", "")

func _record_row(ledger: VBoxContainer, length_label: String, word: String,
		score: String, core: String, won := false) -> void:
	var row := HBoxContainer.new()
	ledger.add_child(row)
	row.custom_minimum_size.y = 42
	UI.ruled(row, 3)
	var length_field := UI.label(length_label, 14, UI.WORD)
	length_field.custom_minimum_size.x = 94 if UI.phone else 140
	row.add_child(length_field)
	var entry := Control.new()
	entry.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(entry)
	if won:
		var imprint := Control.new()
		imprint.size = Vector2(122, 42)
		imprint.position.x = 6
		entry.add_child(imprint)
		UI.stamp(imprint, word, UI.ACCENT, false)
	else:
		var prompt := UI.label(word, 14, UI.MUTED)
		entry.add_child(prompt)
		prompt.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		prompt.offset_left = 6
		prompt.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	for value: String in [score, core]:
		var figure := UI.label(value, 14, UI.INK)
		figure.custom_minimum_size.x = 62 if UI.phone else 146
		figure.draw.connect(func() -> void:
			figure.draw_line(Vector2(-2, -figure.position.y - 3),
				Vector2(-2, row.size.y - figure.position.y + 3), Color(UI.RULE, 0.46)))
		figure.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		row.add_child(figure)

func _passives(body: VBoxContainer) -> void:
	body.alignment = BoxContainer.ALIGNMENT_CENTER
	var grid := GridContainer.new()
	grid.columns = 2 if UI.phone else 3
	grid.add_theme_constant_override("h_separation", 20)
	grid.add_theme_constant_override("v_separation", 26)
	if UI.phone:
		var scroll := ScrollContainer.new()
		scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
		body.add_child(scroll)
		grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		scroll.add_child(grid)
	else:
		body.add_child(grid)
	for id: String in Progression.REQUIREMENTS:
		var owned := id in _progress.unlocked
		UI.printed_card(grid, id, GameSession.Passives.BUFFS[id][0], Callable(), not owned,
			"Unlocked" if owned else _progress.requirement(id))

func _install_layout(panel: Control, spread: BoxContainer, index: Control, fold: Control) -> void:
	var arrange := func() -> void:
		var bounds := get_viewport_rect().size
		spread.vertical = bounds.y > bounds.x
		fold.visible = not spread.vertical
		panel.custom_minimum_size.x = minf(950, bounds.x - 20)
		tabs.custom_minimum_size.y = bounds.y - 160
		index.custom_minimum_size.y = (bounds.y - 300) * 0.48 if spread.vertical else 0.0
	resized.connect(arrange)
	arrange.call()
