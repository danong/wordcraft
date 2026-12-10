extends ScrollContainer

const BoardWords := preload("res://src/board_words.gd")
const Palette := preload("res://src/ui_theme.gd")

var _body: VBoxContainer
var _heading: Label
var _tower: VBoxContainer
var _preview: Label
var _words: Label

func _ready() -> void:
	horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	follow_focus = true
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	_body = VBoxContainer.new()
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.add_theme_constant_override("separation", 12)
	add_child(_body)
	_heading = _label(_body, "TOWER INSPECTOR", 13, Palette.MUTED)
	_tower = VBoxContainer.new()
	_tower.add_theme_constant_override("separation", 7)
	_body.add_child(_tower)
	_preview = _label(_body, "", 13, Palette.WORD)
	_words = _label(_body, "", 13, Palette.WORD)
	set_preview([])
	refresh({}, {}, [])

func refresh(definition: Dictionary, selected: Dictionary, words: Array) -> void:
	_heading.text = "TOWER PREVIEW" if selected.is_empty() and not definition.is_empty() else "TOWER INSPECTOR"
	for child: Node in _tower.get_children():
		_tower.remove_child(child)
		child.queue_free()
	_words.visible = not words.is_empty()
	_words.text = "BOARD WORDS\n" + _word_summaries(words)
	if definition.is_empty():
		_label(_tower, "Select a tower to inspect it, or compose a word to preview its stats.", 15, Palette.MUTED)
		return

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 8)
	_tower.add_child(header)
	var title := _label(header, str(definition["word"]), 23, Palette.tower_color(definition))
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var score := _label(header, "%d pts" % int(definition["score"]), 14, Palette.MUTED)
	score.autowrap_mode = TextServer.AUTOWRAP_OFF
	var delivery: String = definition["delivery"]
	var modifier: String = definition["modifier"]
	var subtype := delivery.capitalize()
	if definition.get("standard", false):
		subtype += " · Standard"
	if not modifier.is_empty():
		subtype += " · " + modifier.capitalize()
	_label(_tower, subtype, 14, Palette.MUTED)
	_tower.add_child(HSeparator.new())

	var stats := Combat.stats(definition, selected.get("bonuses", {}))
	var effects: Array = definition["effects"]
	var metrics := GridContainer.new()
	metrics.columns = 2
	metrics.add_theme_constant_override("h_separation", 18)
	metrics.add_theme_constant_override("v_separation", 3)
	_tower.add_child(metrics)
	_stat(metrics, "Range", "%.1f cells" % stats["range"])
	_stat(metrics, "Interval", "%.2f s" % stats["interval"])
	if effects.has("physical"):
		_stat(metrics, "Impact", "%.1f" % stats["damage"])
	elif not effects.has("poison") and not effects.has("burn"):
		_stat(metrics, "Impact", "%.1f" % (float(stats["damage"]) * 0.58))
	if float(stats["radius"]) > 0.0:
		_stat(metrics, "Area radius", "%.1f cells" % stats["radius"])
	if effects.has("physical") and float(stats["critical"]) > 0.0:
		_stat(metrics, "Crit chance", "%.0f%%" % (float(stats["critical"]) * 100.0))

	var delivery_description := _delivery_description(delivery, modifier, stats)
	if not delivery_description.is_empty():
		_label(_tower, delivery_description, 13, Palette.MUTED)
	if modifier != "critical" and effects.has("physical") and float(stats["critical"]) > 0.0:
		_label(_tower, "Critical hits deal ×1.8 impact.", 13, Palette.MUTED)
	for effect: String in effects:
		_label(_tower, _effect_description(effect, stats), 13, Palette.effect_color(effect))
	var enchantments: Array = selected.get("enchantments", [])
	if not enchantments.is_empty():
		_label(_tower, "ENCHANTMENTS\n" + _word_summaries(enchantments), 13, Palette.ACCENT)

	var senses: Array = definition["definitions"]
	if not senses.is_empty():
		_tower.add_child(HSeparator.new())
		_label(_tower, str(senses[int(definition.get("selected_sense", 0))]), 13, Palette.MUTED)

func set_preview(words: Array) -> void:
	_preview.visible = not words.is_empty()
	_preview.text = "FORMS\n" + _word_summaries(words)

func _stat(parent: GridContainer, caption: String, value: String) -> void:
	var name_label := _label(parent, caption, 14, Palette.MUTED)
	name_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	var metric := _label(parent, value, 14, Palette.INK)
	metric.autowrap_mode = TextServer.AUTOWRAP_OFF
	metric.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	metric.size_flags_horizontal = Control.SIZE_EXPAND_FILL

func _label(parent: Container, value: String, font_size: int, tint: Color) -> Label:
	var label := Palette.label(value, font_size, tint)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(label)
	return label

func _word_summaries(words: Array) -> String:
	var summaries: PackedStringArray = []
	for item: Dictionary in words:
		summaries.append(BoardWords.describe(item))
	return "\n".join(summaries)

func _delivery_description(delivery: String, modifier: String, stats: Dictionary) -> String:
	match modifier:
		"critical": return "Critical hits deal ×1.8 impact."
		"pierce": return "Hits up to two more enemies behind the target."
		"spread": return "Hitting a poisoned target spreads %.1f poison/s within 1.25 cells." % (float(stats["intensity"]) * 0.55)
	match delivery:
		"aura": return "Hits every enemy within tower range."
		"beam": return "Hits enemies along a line through the target."
		"pulse": return "Hits enemies around the target."
	return ""

func _effect_description(effect: String, stats: Dictionary) -> String:
	var duration: float = stats["duration"]
	var intensity: float = stats["intensity"]
	match effect:
		"physical": return "Physical impact is reduced by armor."
		"poison": return "Poison · %.1f/s for %.1f s. Stacks up to %d times." % [intensity, duration, Combat.POISON_LIMIT]
		"burn": return "Burn · %.1f/s for %.1f s. Poison adds 35%% burn damage." % [intensity * 1.7, duration]
		"slow": return "Slow · 48%% less speed for %.1f s." % (duration * 0.85)
		"stun": return "Stun · Stops movement for %.2f s." % minf(duration * 0.27, 0.75)
		"knockback": return "Knockback · Pushes enemies back %.1f cells." % minf(1.15, 0.20 + 0.13 * float(stats["damage"]))
	return effect.capitalize()
