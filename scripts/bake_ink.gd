# Run with a graphical Godot renderer. The game samples only the baked plates.
extends SceneTree

func _initialize() -> void:
	_bake.call_deferred()

func _bake() -> void:
	var viewport := SubViewport.new()
	viewport.transparent_bg = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	var canvas := ColorRect.new()
	var paint := ShaderMaterial.new()
	paint.shader = preload("res://scripts/bake_ink.gdshader")
	canvas.material = paint
	viewport.add_child(canvas)
	for stock in [false, true]:
		viewport.size = Vector2i(512, 512) if stock else Vector2i(2048, 1024)
		canvas.size = viewport.size
		paint.set_shader_parameter("stock", stock)
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		var image := viewport.get_texture().get_image()
		if stock:
			image.convert(Image.FORMAT_RGB8)
		var path := "res://assets/stock.png" if stock else "res://assets/drops.png"
		if image.save_png(path) != OK:
			quit(1)
			return
	quit()
