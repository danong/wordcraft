extends Control

func _ready() -> void:
	print("LEXICON_TD_READY")
	var title := Label.new()
	title.text = "LEXICON TD"
	title.position = Vector2(40, 40)
	add_child(title)
