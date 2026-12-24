extends VBoxContainer

signal close_requested
signal content_changed

const BoardWords := preload("res://src/board_words.gd")
const Palette := preload("res://src/ui_theme.gd")
const CARD_WIDTH := 320.0

var mastered := false
var highlight_score := false
var _italic := FontVariation.new()
var _heading := HBoxContainer.new()
var _scroll: ScrollContainer
var _tower: VBoxContainer
var _preview: Label
var _definition: TowerDefinition
var _definition_known := false
var _current: TowerConfiguration
var _terrain := LevelDefinition.Terrain.ORDINARY
var _enchantments: Array[Dictionary] = []


func content_height() -> float:
	var chrome := get_combined_minimum_size().y - _scroll.get_combined_minimum_size().y
	return chrome + _tower.get_combined_minimum_size().y

func _ready() -> void:
	_italic.base_font = Palette.BOOK
	_italic.variation_transform = Transform2D(Vector2.RIGHT, Vector2(-0.2, 1), Vector2.ZERO)
	add_theme_constant_override("separation", 8)
	add_child(_heading)
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(_scroll)
	_tower = VBoxContainer.new()
	_tower.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tower.add_theme_constant_override("separation", 6)
	_scroll.add_child(_tower)
	_tower.minimum_size_changed.connect(content_changed.emit)
	minimum_size_changed.connect(content_changed.emit)
	refresh(null, null, [])

func refresh(definition: TowerDefinition, selected: TowerInstance, words: Array[Dictionary],
		prospective: TowerConfiguration = null,
		tile := LevelDefinition.Terrain.ORDINARY, definition_known := false) -> void:
	if definition != _definition and definition != null:
		_tower.create_tween().tween_property(_tower, "modulate:a", 1.0, 0.18).from(0.5)
	_definition = definition
	_definition_known = definition_known
	_enchantments = words.filter(func(item: Dictionary) -> bool:
		return selected != null and item["members"].has(selected.cell))
	_terrain = selected.terrain if selected != null else tile
	_current = selected.effective_configuration if selected != null else prospective
	_render(_current)

func set_preview(captions: PackedStringArray, undiscovered: bool) -> void:
	_preview.visible = not captions.is_empty()
	_preview.text = "FORMS\n" + "\n".join(captions)
	if undiscovered:
		var prompt := "Construct to discover the enchantment." if _definition_known else "Undiscovered enchantment"
		_preview.text += "\n" + prompt

func _render(configuration: TowerConfiguration) -> void:
	for child in _heading.get_children():
		_heading.remove_child(child)
		child.queue_free()
	_heading.visible = _definition != null and not Palette.phone
	for child in _tower.get_children():
		_tower.remove_child(child)
		child.queue_free()
	_preview = _label(_tower, "", 13, Palette.WORD)
	_preview.hide()
	if _definition == null:
		_label(_tower, "Select a tower or compose a word.", 15, Palette.MUTED)
		return
	var header := _heading
	if Palette.phone:
		header = HBoxContainer.new()
		_tower.add_child(header)
	var tint := Palette.tower_color(_definition) if configuration != null else Palette.INK
	var title := _label(header, _definition.word, 27, tint)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var score := _label(header, "%d pts" % _definition.score, 14, Palette.MUTED)
	if highlight_score:
		score.add_theme_color_override("font_color", Palette.INK)
		score.add_theme_stylebox_override("normal", Palette.wash(0.4))
	if not Palette.phone:
		var close := Palette.button(header, "×", close_requested.emit)
		close.tooltip_text = "Close"
		close.custom_minimum_size.x = 32
		close.add_theme_font_size_override("font_size", 20)
		var available := CARD_WIDTH - score.get_combined_minimum_size().x - 48
		var width := title.get_combined_minimum_size().x
		if width > available:
			title.add_theme_font_size_override("font_size", floori(27 * available / width))
	var gloss: String = GameSession.ElementRules.definitions.get(_definition.word, "")
	if not gloss.is_empty():
		var meaning := _label(_tower, gloss, 14, Palette.MUTED)
		meaning.add_theme_font_override("font", _italic)
		meaning.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		meaning.max_lines_visible = 3
		meaning.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	if _definition_known or _current != null:
		var reason: String = GameSession.ElementRules.reasons.get(_definition.word, "")
		if not reason.is_empty():
			var chain := _label(_tower, reason, 14, Palette.WORD)
			chain.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_tower.add_child(HSeparator.new())
	_tower.move_child(_preview, -1)
	if configuration == null:
		if _terrain in LevelDefinition.ENHANCEMENTS:
			_label(_tower, "Terrain · " + LevelDefinition.terrain_label(_terrain), 13, Palette.MUTED)
		if mastered:
			var shape := GameSession.ElementRules.delivery_for(_definition.word)
			var rule: String = GameSession.ElementRules.SPELLING[shape]
			_label(_tower, shape.capitalize() + " · " + rule, 14, Palette.WORD)
		if not _definition_known:
			_label(_tower, "Build to reveal.", 14, Palette.MUTED)
		return
	if _terrain in LevelDefinition.ENHANCEMENTS:
		var caption := LevelDefinition.terrain_label(_terrain)
		var suffix := "" if configuration.terrain_applied else " · no stat change"
		var terrain := _label(_tower, "Terrain · " + caption + suffix, 13,
			Palette.WORD if configuration.terrain_applied else Palette.MUTED)
		Palette.stat_tooltip(terrain, {
			LevelDefinition.Terrain.DMG: "Doubles damage dealt by damaging effects.",
			LevelDefinition.Terrain.BURN: "Doubles burn damage per second.",
			LevelDefinition.Terrain.PSN: "Doubles poison damage per second.",
			LevelDefinition.Terrain.RNG: "Doubles attack reach.",
			LevelDefinition.Terrain.SPD: "Doubles attack frequency, up to the interval cap.",
		}[_terrain])
	var influence := configuration.influence
	if influence and influence.radius > 0:
		var bonus := ElementalInfluence.describe(influence.element, influence.strength)
		_label(_tower, "Influence · %.1f range · %s" % [influence.radius, bonus], 13, Palette.ACCENT)
	if influence:
		for key in configuration.support_bonuses:
			var bonus := ElementalInfluence.describe(key, configuration.support_bonuses[key])
			_label(_tower, "%s · %s" % [key.capitalize(), bonus], 13, Palette.MUTED)
	for resolved in configuration.behaviors:
		_show_behavior(resolved)
	if not _enchantments.is_empty():
		_tower.add_child(HSeparator.new())
		for word: Dictionary in _enchantments:
			_label(_tower, "Word · " + BoardWords.describe(word), 13, Palette.WORD)

func _show_behavior(resolved: ResolvedBehavior) -> void:
	var attack := resolved.behavior
	var shape := "Blast" if attack.delivery == "pulse" else attack.delivery.capitalize()
	var stats := resolved.parameters
	var base := _definition.behaviors[0]
	if base.element != attack.element or base.affinity != attack.affinity:
		var original := GameSession.ElementRules.affinity_label(base.element, base.affinity)
		_label(_tower, "Base · " + original, 13, Palette.MUTED)
	if not attack.special.is_empty():
		_label(_tower, attack.special, 18, Palette.ACCENT)
	var current := GameSession.ElementRules.affinity_label(attack.element, attack.affinity)
	_label(_tower, current + " · " + shape, 16, Palette.INK)
	_label(_tower, "%.1f dmg · %.2fs · %.1f range" % [
		stats.damage if attack.element == "physical" else stats.damage * 0.78,
		stats.interval, stats.reach], 14, Palette.WORD)

func _label(parent: Container, value: String, font_size: int, tint: Color) -> Label:
	var label := Palette.label(value, font_size, tint)
	label.autowrap_mode = TextServer.AUTOWRAP_OFF
	parent.add_child(label)
	return label
