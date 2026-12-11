extends RefCounted

const Values := preload("res://src/snapshot_values.gd")

const MAX_BYTES := 2 * 1024 * 1024

var _directory: String

func _init(directory: String) -> void:
	_directory = directory

func absolute_directory() -> String:
	return ProjectSettings.globalize_path(_directory)

func available() -> bool:
	return not OS.has_feature("web") or OS.is_userfs_persistent()

func read_record(name: String, version: int, legacy := 0, older := 0) -> Dictionary:
	if not available():
		return {"error": "unavailable"}
	if FileAccess.file_exists(_directory):
		return {"error": "unreadable"}
	var path := _path(name)
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		var error := FileAccess.get_open_error()
		return {} if error == ERR_FILE_NOT_FOUND else {"error": "unreadable"}
	if file.get_length() > MAX_BYTES:
		return {"error": "damaged"}
	var parser := JSON.new()
	if parser.parse(file.get_as_text()) != OK or not parser.data is Dictionary:
		return {"error": "damaged"}
	var record: Dictionary = parser.data
	if record.get("kind") != name or not Values.integer(record.get("version"), 1, 2147483647):
		return {"error": "damaged"}
	if record.version != version and record.version != legacy and record.version != older:
		return {"error": "from another version"}
	if not record.get("data") is Dictionary:
		return {"error": "damaged"}
	return {"data": record.data, "version": int(record.version)}

func write_record(name: String, version: int, data: Dictionary) -> Error:
	if not available():
		return ERR_UNAVAILABLE
	var bytes := JSON.stringify({"kind": name, "version": version, "data": data}, "", true, true).to_utf8_buffer()
	if bytes.size() > MAX_BYTES:
		return ERR_OUT_OF_MEMORY
	var directory_error := DirAccess.make_dir_recursive_absolute(_directory)
	if directory_error != OK:
		return directory_error
	var path := _path(name)
	var temporary := path + ".tmp"
	var file := FileAccess.open(temporary, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	var written := file.store_buffer(bytes)
	file.flush()
	var error := file.get_error()
	file.close()
	if not written or error != OK:
		return ERR_FILE_CANT_WRITE
	error = DirAccess.rename_absolute(temporary, path)
	if error == OK:
		_sync()
	return error

func clear_record(name: String) -> Error:
	if not available():
		return ERR_UNAVAILABLE
	var path := _path(name)
	if not FileAccess.file_exists(path):
		return OK
	var error := DirAccess.remove_absolute(path)
	if error == OK:
		_sync()
	return error

func _path(name: String) -> String:
	return _directory.path_join(name + ".json")

func _sync() -> void:
	if OS.has_feature("web"):
		JavaScriptBridge.force_fs_sync()


func names_with_prefix(prefix: String) -> PackedStringArray:
	var names := PackedStringArray()
	var directory := DirAccess.open(_directory)
	if directory == null:
		return names
	for file: String in directory.get_files():
		if file.begins_with(prefix) and file.ends_with(".json"):
			names.append(file.trim_suffix(".json"))
	return names
