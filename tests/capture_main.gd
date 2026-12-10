extends SceneTree

const Main := preload("res://src/main.gd")

func _initialize() -> void:
	_capture.call_deferred()

func _capture() -> void:
	var game := preload("res://scenes/main.tscn").instantiate() as Main
	root.add_child(game)
	var expected := ""
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--seed-word="):
			expected = Main.Session.normalize(argument.trim_prefix("--seed-word="))
	if not game.session.corpus_ready or game.session.level.seed_word != expected:
		printerr("Main scene did not select the requested level.")
		quit(1)
		return
	await process_frame
	await RenderingServer.frame_post_draw
	var frame := root.get_texture().get_image()
	quit(frame.save_png("res://build/generated-main.png"))
