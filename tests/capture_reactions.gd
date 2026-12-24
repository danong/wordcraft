extends SceneTree
const Fixture = preload("res://tests/game_fixture.gd")


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	var app = preload("res://src/main.gd").new()
	app.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var level = preload("res://src/default_level.gd").create(CampaignBalance.parse("tiers-v10"))
	app.session = GameSession.new(
		level,
		Fixture.local_corpus(["FIRE", "WATER"]),
		false,
		CampaignConfig.authored(level, "Shorthand")
	)
	Fixture.place(app.session, "FIRE", Vector2i(1, 1))
	Fixture.place(app.session, "WATER", Vector2i(2, 1))
	app.session.rack = "FIREWATER"
	root.add_child(app)
	await process_frame
	var view = app.campaign
	for i in 4:
		view.rack_view._pull(i)
	await process_frame
	await _save("sale")
	view._publish()
	await _save_transfer(view, "sale")
	view._start_wave()
	await _save_transfer(view, "recycle")
	view.set_physics_process(false)
	var battle = app.session.combat
	var pair = app.session.towers
	var targets = []
	for i in 17:
		var enemy = Fixture.spawn_enemy(battle, battle._routes[0], i * 0.65, 100)
		enemy.kind = ["ordinary", "runner", "tank"][i % 3]
		targets.append(enemy)
	for mode in ["one", "crowd", "reduced"]:
		view.board.reduced_motion = mode == "reduced"
		view.speed = 2 if mode == "crowd" else 1
		for i in targets.size():
			if mode == "one" and i != 6:
				continue
			for tower in pair:
				EffectResolution.apply(
					battle, targets[i], tower.effective_configuration.behaviors[0], 2, tower
				)
		view._next_stamp()
		view.board.feedback.advance(0.15)
		view.board.queue_redraw()
		await create_timer(0.34).timeout
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://build/steam-" + mode + ".png")
	quit()


func _save(label: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://build/" + label + ".png")


func _save_transfer(view: Control, label: String) -> void:
	const Transfer = preload("res://src/presentation/ink_transfer.gd")
	var overlay := view.get_child(-1) as Transfer
	overlay.process_mode = Node.PROCESS_MODE_DISABLED
	for i in 12:
		overlay._advance(i / 12.0)
		await _save("%s-%02d" % [label, i])
	overlay.hide()
