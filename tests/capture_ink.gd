extends SceneTree
const Ink = preload("res://src/presentation/ink.gd")

var phase := -1.0


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	var page = Control.new()
	root.add_child(page)
	page.draw.connect(
		func():
			page.draw_rect(Rect2(0, 0, 1120, 810), Color("f8f4e8"))
			if phase >= 0:
				_samples(page, phase)
				return
			for i in 6:
				var enemy = Combat.Enemy.new()
				enemy.kind = ["ordinary", "runner", "tank"][i % 3]
				enemy.progress = i % 2
				page.draw_set_transform(Vector2(110 + i * 180, 105), 0, Vector2.ONE * 5)
				Ink.creature(page, Vector2.ZERO, enemy, true, i / 3)
			page.draw_set_transform(Vector2.ZERO, 0)
			for i in 12:
				var key = Ink.PLATES.keys()[i]
				var pos = Vector2(140 + i % 4 * 280, 290 + floor(i / 4.0) * 188)
				Ink.reaction(page, pos, 58, key, 0.48)
				page.draw_string(
					preload("res://src/ui_theme.gd").DISPLAY,
					pos + Vector2(-80, 88),
					key.capitalize(),
					HORIZONTAL_ALIGNMENT_CENTER,
					160,
					20,
					Color.BLACK
				)
	)
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://build/almanac.png")
	page.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	for frame in 24:
		phase = frame / 24.0
		page.queue_redraw()
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://build/plate-%02d.png" % frame)
	quit()


func _samples(page: Control, t: float) -> void:
	for i in Ink.EFFECTS.size():
		var pos := Vector2(60 + i * 76, 40)
		Ink.status(page, pos, 22, Ink.EFFECTS[i], Ink.color("physical"))
		Ink.status(page, pos + Vector2(0, 30), 5, Ink.EFFECTS[i], Ink.color("physical"))
	for i in 12:
		var id: String = Ink.ids[i]
		var x := 80 + (i % 4) * 260
		var y := 90 + (i / 4) * 150
		for j in 3:
			var box := Rect2(x + j * 78, y, 78, 116)
			page.draw_rect(box, [Color("fffaed"), Color("283438"), Color("c0d0bf")][j])
			if j == 2:
				page.draw_line(box.position, box.end, Color("485450"), 3)
			Ink.flourish(page, box.get_center(), 27, id, t, Ink.color(Ink.PLATES[id][0]))
	for i in 8:
		for j in 2:
			var p := Vector2(110 + i * 126, 590 + j * 70)
			page.draw_rect(
				Rect2(p - Vector2(62, 35), Vector2(126, 70)),
				Color("384042") if j else Color("fff8e5")
			)
			Ink.mark(page, p - Vector2(26, 0), 20, Ink.ELEMENTS[i])
			Ink.mark(page, p + Vector2(22, 0), 6, Ink.ELEMENTS[i])
	for i in 9:
		var enemy := Combat.Enemy.new()
		enemy.kind = ["ordinary", "runner", "tank"][i % 3]
		page.draw_set_transform(Vector2(110 + i * 112, 747), 0, Vector2.ONE * (1 + i / 3))
		Ink.creature(page, Vector2.ZERO, enemy, true, int(t * 6) % 2)
	page.draw_set_transform(Vector2.ZERO, 0)
