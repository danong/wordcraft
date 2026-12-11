class_name ResultCopy
extends VBoxContainer

const UI := preload("res://src/ui_theme.gd")

var _text: String
var _button: Button
var _fallback: TextEdit
var _success: JavaScriptObject
var _failure: JavaScriptObject

func setup(result: Dictionary) -> void:
	_text = ResultShare.format(result)
	_button = UI.button(self, "Copy result", _copy)
	_fallback = TextEdit.new()
	_fallback.editable = false
	_fallback.text = _text
	_fallback.add_theme_font_size_override("font_size", 14)
	_fallback.custom_minimum_size.y = 116
	_fallback.scroll_fit_content_width = true
	add_child(_fallback)
	_fallback.hide()

func _copy() -> void:
	if OS.has_feature("web"):
		var navigator := JavaScriptBridge.get_interface("navigator")
		if navigator != null and navigator.clipboard != null:
			_success = JavaScriptBridge.create_callback(_copied)
			_failure = JavaScriptBridge.create_callback(_select_text)
			navigator.clipboard.writeText(_text).then(_success, _failure)
			return
	elif DisplayServer.has_feature(DisplayServer.FEATURE_CLIPBOARD):
		DisplayServer.clipboard_set(_text)
		if DisplayServer.clipboard_get() == _text:
			_copied([])
			return
	_select_text([])

func _copied(_args: Array) -> void:
	if is_inside_tree():
		_button.text = "Copied"
		print("WORDCRAFT_SHARE COPIED")
		create_tween().tween_callback(_reset_caption).set_delay(1.5)

func _reset_caption() -> void:
	_button.text = "Copy result"

func _select_text(_args: Array) -> void:
	if is_inside_tree():
		_fallback.show()
		_fallback.grab_focus()
		_fallback.select_all()
		_button.text = "Select result text"
		print("WORDCRAFT_SHARE SELECTED")
