extends SceneTree

const Fixture := preload("res://tests/game_fixture.gd")
const Generator := preload("res://src/level_generator.gd")
const Main := preload("res://src/main.gd")
const Records := preload("res://src/local_records.gd")
const MAIN_SCENE := preload("res://scenes/main.tscn")

var _directory := "user://test-persistence-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()]
var _store := WordcraftPersistence.new(_directory)
var _corpus := Fixture.local_corpus()
var _failed := 0

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	_check_records()
	_check_trace()
	_check_lifecycle()
	_check_isolation()
	_check_profile()
	_check_completion_retry()
	_check_daily()
	_check_checkpoint_migration()
	_check_progression()
	_remove_tree(_directory)
	quit(1 if _failed else 0)

func _check(condition: bool, message: String) -> void:
	if not condition:
		_failed += 1
		push_error(message)

func _remove_tree(path: String) -> void:
	for name: String in DirAccess.get_files_at(path):
		DirAccess.remove_absolute(path.path_join(name))
	for name: String in DirAccess.get_directories_at(path):
		_remove_tree(path.path_join(name))
	DirAccess.remove_absolute(path)

func _encode(data: Variant) -> String:
	return JSON.stringify(data, "", true, true)

func _write(path: String, value: String) -> void:
	var file := FileAccess.open(_directory.path_join(path), FileAccess.WRITE)
	file.store_string(value)
	file.close()

func _check_records() -> void:
	var settings := ApplicationSettings.new()
	_store.load_settings(settings)
	_check(_store.load_campaign(_corpus) == null and _store.campaign_feedback.is_empty()
		and settings.speed == ApplicationSettings.Speed.NORMAL and not settings.reduced_motion,
		"Missing records use defaults and offer no Continue")
	var records := Records.new(_directory)
	_check(records.write_record("settings", 1, {"reduced_motion": true, "future_field": "ignored"}) == OK,
		"Settings accept extensions")
	_store.load_settings(settings)
	_check(settings.speed == ApplicationSettings.Speed.NORMAL and settings.reduced_motion,
		"Missing preferences default independently")
	_write("campaign.json", "{truncated")
	var broken := _contents("campaign")
	_check(_store.load_campaign(_corpus) == null and not _store.campaign_feedback.is_empty()
		and _contents("campaign") == broken and _store.settings_feedback.is_empty(),
		"Corrupt checkpoint is preserved and settings load independently")
	var snapshot := Fixture.opening_session().build_snapshot()
	records.write_record("campaign", 999, snapshot)
	var newer := _contents("campaign")
	_check(_store.load_campaign(_corpus) == null and _store.campaign_feedback.contains("version")
		and _contents("campaign") == newer, "Unknown campaign version is preserved")
	records.write_record("settings", 1, {"speed": 4})
	var invalid_settings := ApplicationSettings.new()
	_store.load_settings(invalid_settings)
	_check(invalid_settings.speed == ApplicationSettings.Speed.NORMAL and not _store.settings_feedback.is_empty(),
		"Invalid speed uses defaults and reports the problem")
	records.write_record("settings", 2, {})
	var newer_settings := _contents("settings")
	_store.load_settings(invalid_settings)
	_check(_store.settings_feedback.contains("version") and _contents("settings") == newer_settings,
		"Unknown settings version is preserved on load")
	_store.clear_campaign()
	_store.save_settings(settings)
	_check(not FileAccess.file_exists(_directory.path_join("campaign.json")) and _contents("settings") != newer_settings,
		"Explicit settings changes replace an unsupported record without creating a campaign")

	_store.save_campaign(GameSession.new(Fixture.legacy_level(), _corpus))
	_write("campaign.json.tmp", "{unfinished")
	_check(_store.load_campaign(_corpus) != null, "Interrupted staging write leaves the prior checkpoint intact")
	var saved_id := _store.loaded_attempt.id
	_check(_store.load_campaign(_corpus) != null and _store.loaded_attempt.id == saved_id, "Campaign identity is stable")
	var previous := _contents("campaign")
	DirAccess.remove_absolute(_directory.path_join("campaign.json.tmp"))
	DirAccess.make_dir_absolute(_directory.path_join("campaign.json.tmp"))
	_store.save_campaign(Fixture.opening_session())
	_check(not _store.campaign_feedback.is_empty() and _contents("campaign") == previous,
		"Failed write preserves the prior checkpoint and reports the problem")
	DirAccess.remove_absolute(_directory.path_join("campaign.json.tmp"))
	_write("blocked", "file instead of directory")
	var unavailable := WordcraftPersistence.new(_directory.path_join("blocked"))
	unavailable.save_settings(settings)
	_check(not unavailable.settings_feedback.is_empty(), "Unavailable settings storage reports failure")
	_store.clear_campaign()

func _check_trace() -> void:
	var generated := Generator.generate("FIRESTORMS", CampaignBalance.parse("tiers-v8")).level
	var generated_snapshot := _encode(generated.snapshot())
	var generated_copy := LevelDefinition.from_snapshot(JSON.parse_string(generated_snapshot))
	_check(generated_copy != null and _encode(generated_copy.snapshot()) == generated_snapshot,
		"Generated wave parameters retain their exact floating-point representation")
	var fixture := Fixture.alternate_level()
	var level := LevelDefinition.create(fixture.size,
		[[Vector2i(0, 1), Vector2i(3, 1), Vector2i(3, 4)],
		[Vector2i(7, 12), Vector2i(7, 8)]],
		[fixture.wave_at(1), fixture.wave_at(1), fixture.wave_at(0)],
		20, "FIRESTONE", -9223372036854775807,
		{Vector2i(3, 0): LevelDefinition.Terrain.DMG, Vector2i(4, 0): LevelDefinition.Terrain.BLOCKED},
		9223372036854775807, -9223372036854775808, "FIRE", fixture.balance)
	var level_copy := LevelDefinition.from_snapshot(JSON.parse_string(_encode(level.snapshot())))
	_check(level_copy != null and _encode(level_copy.snapshot()) == _encode(level.snapshot()),
		"Complete level round trip preserves route order, terrain, mixes, armor and signed seeds")
	var setup := CampaignConfig.restore(_corpus, "FIRE", "FIRE", "Workshop", level.balance, "campaign")
	var run := GameSession.new(level, _corpus, true, setup)
	for placement: Array in [["AIM", 1, 0], ["RAT", 2, 0], ["TEA", 3, 0], ["COACH", 2, 2], ["MINT", 4, 1]]:
		_check(Fixture.place(run, placement[0], Vector2i(placement[1], placement[2])).is_empty(), "Fixture places tower")
	var site := Vector2i(3, 0)
	_check(Fixture.upgrade(run, "STONE", site, 2).is_empty(), "Fixture installs upgrade in slot 3")
	run.start_wave()
	Fixture.advance(run, 2000)
	_check(run.can_build() and run.combat.wave == 1, "Fixture reaches a real wave boundary")
	run.combat.award_coins(run.towers.back(), 0.375)
	run.towers[2].cooldowns[0] = 0.12345678901234567
	run.rng.state = -9223372036854775808
	_store.save_campaign(run)
	var restored := _store.load_campaign(_corpus)
	_check(restored != null, "Restore validated checkpoint")
	if restored == null:
		return
	_check(_encode(restored.build_snapshot()) == _encode(run.build_snapshot()) and restored.corpus == _corpus,
		"Round trip retains resources, progression, full RNG integers, cooldowns and income remainders")
	var tower := restored.tower_at(site)
	_check(tower.terrain == LevelDefinition.Terrain.DMG and not restored.level.is_buildable(Vector2i(4, 0))
		and tower.cooldowns[0] == run.towers[2].cooldowns[0]
		and tower.upgrades[2].word == "STONE" and restored.board_words[0].text == "ART"
		and not tower.support_bonuses.is_empty() and tower.bonuses == run.towers[2].bonuses,
		"Restore derives terrain, board-word enchantments, upgrades and incoming support")
	_check(run.exchange() and restored.exchange() and run.rack == restored.rack, "Subsequent reroll draws identical letters")
	for wave: int in range(1, level.wave_count):
		_check(_trace(run) == _trace(restored), "Wave %d spawns, events, damage, core, payouts and rack agree per tick" % (wave + 1))
	_store.clear_campaign()

	var valid := Fixture.opening_session()
	Fixture.place(valid, "FIRE", Vector2i.ZERO)
	for invalid: String in ["rack", "capacity", "rng", "wave", "coins", "word", "cell", "upgrades", "cooldowns", "route"]:
		var data := valid.build_snapshot()
		match invalid:
			"rack": data.rack = "BAD!"
			"capacity": data.capacity = 9
			"rng": data.rng = "99999999999999999999"
			"wave": data.combat.wave = valid.level.wave_count
			"coins": data.coins = -1
			"word": data.towers[0].word = "ZZZZZZ"
			"cell": data.towers[0].cell = data.level.routes[0][0]
			"upgrades": data.towers[0].upgrades = ["FIRE", "FIRE", null]
			"cooldowns": data.towers[0].cooldowns = []
			"route": data.level.routes[0][1] = data.level.routes[0][0]
		_check(GameSession.from_build_snapshot(data, _corpus) == null, "Reject invalid %s" % invalid)

func _trace(run: GameSession) -> Array:
	var trace: Array = []
	run.start_wave()
	for tick: int in 2000:
		run.step()
		var enemies: Array = []
		for enemy: Combat.Enemy in run.combat.enemies:
			enemies.append([enemy.kind, enemy.route[0], enemy.hp, enemy.position, enemy.armor])
		var events: Array = []
		for event: GameplayEvent in run.combat.events:
			events.append([event.kind, event.source.cell if event.source != null else null,
				event.target.kind if event.target != null else null])
		trace.append([enemies, events, run.coins, run.combat.core])
		if not run.combat.active:
			break
	trace.append([run.combat.outcome, run.rack, run.rng.state, run.combat.build_snapshot(run.towers)])
	return trace

func _contents(name: String) -> String:
	return FileAccess.get_file_as_string(_directory.path_join(name + ".json"))

func _launch() -> Main:
	var app := MAIN_SCENE.instantiate() as Main
	app.corpus = _corpus
	app.persistence = WordcraftPersistence.new(_directory)
	root.add_child(app)
	return app

func _check_lifecycle() -> void:
	var app := _launch()
	app._show_settings()
	app.settings_screen.speed.select(1)
	app.settings_screen.speed.item_selected.emit(1)
	app.settings_screen.motion.button_pressed = true
	var saved_settings := _contents("settings")
	app._close_settings()
	Fixture.win(app.profile, "FIST")
	app._show_seed("FIRE")
	app.seed_selection._submit()
	var run := app.session
	var fresh := _contents("campaign")
	_check(not fresh.is_empty(), "New campaign saves immediately")
	var site := Vector2i.ZERO
	for y: int in run.level.size.y:
		for x: int in run.level.size.x:
			if run.buildable(Vector2i(x, y)):
				site = Vector2i(x, y)
				break
		if run.buildable(site):
			break
	Fixture.configure(run, "FIRE", 30)
	_check(run.preview_placement("FIRE", site) != null and not run.place("BAD", site).is_empty()
		and _contents("campaign") == fresh, "Preview and failed command leave the file untouched")
	_check(Fixture.place(run, "FIRE", site).is_empty() and _contents("campaign") != fresh,
		"Successful placement checkpoints")
	var previous := _contents("campaign")
	Fixture.configure(run, "STONE", 30)
	_check(run.publish("STONE") and _contents("campaign") != previous, "Publication checkpoints")
	previous = _contents("campaign")
	_check(not run.publish("RAT") and _contents("campaign") == previous,
		"Rejected publication preserves checkpoint")
	Fixture.configure(run, "FIRE", 30)
	_check(run.expand_rack() and _contents("campaign") != previous, "Rack expansion checkpoints")
	previous = _contents("campaign")
	_check(run.exchange() and _contents("campaign") != previous, "Reroll checkpoints")
	run.coins += 1
	app.campaign.wave_button.pressed.emit()
	var pre_wave := _contents("campaign")
	_check(pre_wave != previous and run.combat.active, "Wave starts after its updated build checkpoint")
	Fixture.advance(run, 60)
	_check(run.combat.active and not run.exchange() and _contents("campaign") == pre_wave,
		"Combat ticks and failed combat commands preserve pre-wave checkpoint")
	app._show_pause()
	app._show_menu()
	app._show_seed("STONE")
	_check(app.screen == Main.Screen.SEED and app.dialog == null, "Replacement previews setup")
	app._show_menu()
	app._resume()
	_check(app.session == run and app.session.combat.active and _contents("campaign") == pre_wave,
		"Cancel and navigation preserve the on-disk checkpoint and in-memory defense")
	app.free()
	app = _launch()
	_check(not app.continue_button.disabled and app.settings.speed == ApplicationSettings.Speed.DOUBLE
		and app.settings.reduced_motion, "Fresh application loads settings and enables Continue")
	app._show_seed("STONE")
	_check(app.screen == Main.Screen.SEED and app.dialog == null, "Disk-only continuation survives preview")
	app._show_menu()
	app.continue_button.pressed.emit()
	run = app.session
	_check(run.can_build() and run.combat.wave == 0 and run.published
		and run.tower_at(site).definition.entry.word == "FIRE"
		and _contents("campaign") == pre_wave, "Reload restores the exact pre-wave build")
	run.start_wave()
	run.combat.core = 0
	run.step()
	_check(app.screen == Main.Screen.COMPLETION and run.combat.outcome == "lost"
		and _store.load_campaign(_corpus) == null, "Defeat clears Continue")
	app._restart()
	_check(_store.load_campaign(_corpus) != null, "Restart initializes a new checkpoint")
	app._show_pause()
	app._show_menu()
	app._show_seed("STONE")
	app.seed_selection._submit()
	_check(_store.load_campaign(_corpus).level.seed_word == "STONE" and _contents("settings") == saved_settings,
		"Confirmed new run replaces just the campaign")
	var alternate := GameSession.new(Fixture.alternate_level(), _corpus)
	app._begin_campaign(alternate)
	alternate.start_wave()
	Fixture.advance(alternate, 3000)
	_check(alternate.combat.wave == 1 and _store.load_campaign(_corpus).combat.wave == 1
		and alternate.rack == _store.load_campaign(_corpus).rack, "Wave clear checkpoints after replenishment")
	alternate.start_wave()
	Fixture.advance(alternate, 3000)
	_check(alternate.combat.outcome == "won" and _store.load_campaign(_corpus) == null
		and _contents("settings") == saved_settings, "Victory clears just the campaign")
	app.free()

func _check_isolation() -> void:
	var normal_save := FileAccess.get_sha256("user://records-v9/campaign.json") if FileAccess.file_exists("user://records-v9/campaign.json") else ""
	var app := MAIN_SCENE.instantiate() as Main
	app.session = Fixture.alternate_session()
	root.add_child(app)
	app._restart()
	app.dialog.confirmed.emit()
	_check(app.persistence == null, "Authored session has no application persistence")
	app.free()
	app = MAIN_SCENE.instantiate() as Main
	app.corpus = _corpus
	root.add_child(app)
	_check(app.persistence == null, "Headless launch does not attach player storage")
	var after := FileAccess.get_sha256("user://records-v9/campaign.json") if FileAccess.file_exists("user://records-v9/campaign.json") else ""
	_check(after == normal_save, "Fixture actions did not touch player progress")
	app.free()

func _check_profile() -> void:
	var app := _launch()
	_store.reset_profile(app.profile)
	app._begin_campaign(Fixture.alternate_session())
	var run := app.session
	var id := app.attempt.id
	var base_count := app.profile.campaigns.size()
	var first := Vector2i(0, 0)
	Fixture.configure(run, "TEA")
	run.hints()
	run.preview_placement("TEA", first)
	run.place("TEA", Vector2i(-1, -1))
	_check(not app.profile.discoveries.has("TEA"), "Hints, previews and rejected commands do not discover")
	Fixture.place(run, "TEA", first)
	_check(app.profile.discoveries["TEA"].has("upgrade")
		and app.profile.discovered_in(id) == PackedStringArray(["TEA  ·  Tower, Upgrade"]),
		"First construction records both roles before installation")
	Fixture.place(run, "EAT", Vector2i(1, 0))
	Fixture.place(run, "ART", Vector2i(2, 0))
	Fixture.upgrade(run, "TEA", first)
	Fixture.place(run, "TEA", Vector2i(5, 0))
	_check(app.profile.discoveries["TEA"].size() == 3 and app.profile.discovered_in(id).size() == 3,
		"Construction, installation and enchantment record each role once")
	var saved := _contents("profile")
	app.free()
	app = _launch()
	app._resume()
	_check(app.attempt.id == id and _contents("profile") == saved,
		"Continue restores identity and does not re-register discovery")
	app._show_dictionary()
	_check(app.dictionary_screen._matches.has("TEA"), "Dictionary displays discovered entries")
	app.dictionary_screen._search.text = "ea"
	app.dictionary_screen._search.text_changed.emit("ea")
	app.dictionary_screen._role.select(3)
	app.dictionary_screen._role.item_selected.emit(3)
	_check(app.dictionary_screen._matches == ["TEA"], "Search and role filters combine")
	app.dictionary_screen._search.text = ""
	app.dictionary_screen._search.text_changed.emit("")
	app.dictionary_screen._role.select(0)
	app.dictionary_screen._role.item_selected.emit(0)
	app.dictionary_screen._sort.select(1)
	app.dictionary_screen._sort.item_selected.emit(1)
	var matches := app.dictionary_screen._matches
	_check(matches.find("ART") < matches.find("EAT") and matches.find("EAT") < matches.find("TEA"),
		"Equal scores sort by spelling")
	app.dictionary_screen._select(matches.find("ART"))
	var art := app.dictionary_screen.elemental.identity("ART")
	var details := app.dictionary_screen._details.get_parsed_text()
	_check(details.contains(GameSession.ElementRules.affinity_label(art.element, art.affinity))
		and details.contains(GameSession.ElementRules.definitions.ART)
		and details.contains(GameSession.ElementRules.reasons.ART)
		and not details.contains("Board ·"),
		"Construction reveals tower details while board discovery stays independent")
	var entry := LexicalEntry.new()
	entry.word = "ZEPHYR"
	entry.senses = ["A selected interpretation"]
	app.profile.discover(entry.word, "board", id, 1)
	_check(app.dictionary_screen._knowledge.lexical_definitions(entry).is_empty(),
		"Board discovery does not identify a sole classifier-selected definition")
	app._restart()
	app.dialog.confirmed.emit()
	_check(app.attempt.id != id and app.profile.campaigns.size() == base_count, "Restart creates a new unfinished attempt")
	run = app.session
	run.start_wave()
	run.combat.core = 0
	run.step()
	_check(app.profile.statistics().completed == base_count + 1, "Defeat adds one completion")
	var ended := app.attempt
	var result: Dictionary = app.profile.campaigns[ended.id]
	app.free()
	var records := Records.new(_directory)
	records.write_record("completion-" + ended.id, 1, result)
	_store.save_campaign(Fixture.opening_session(), ended)
	app = _launch()
	_check(app.continue_button.disabled and app.profile.campaigns.size() == base_count + 1,
		"Durable result deduplicates a recovery receipt and suppresses stale Continue")
	app.free()
	records.write_record("completion-" + ended.id, 1, result)
	records.write_record("profile", 9, {})
	var broken := _contents("profile")
	var settings := _contents("settings")
	app = _launch()
	_check(app.persistence.profile_locked and _contents("profile") == broken
		and app.profile.campaigns.has(ended.id), "Unsupported profile is preserved while the pending result is recovered in memory")
	_check(app.persistence.reset_profile(app.profile) and _contents("settings") == settings,
		"Explicit profile reset preserves settings")
	app.persistence.retry_profile(app.profile)
	_check(not app.persistence.profile_locked and app.profile.campaigns.has(ended.id),
		"Pending completion saves after reset")
	app.profile.tutorial_choice = "play"
	app.persistence.retry_profile(app.profile, true)
	app.free()

	_store.save_campaign(Fixture.opening_session(), CampaignAttempt.new())
	app = _launch()
	app._resume()
	records.write_record("completion-" + ended.id, 1, result)
	app._show_pause()
	app._show_settings()
	for child: Node in app.settings_screen.find_children("*", "Button", true, false):
		var button := child as Button
		if button.text != "Reset profile":
			continue
		button.pressed.emit()
		app.dialog.canceled.emit()
		_check(app.session != null and app.profile.tutorial_choice == "play",
			"Cancel preserves the active campaign and profile")
		button.pressed.emit()
		app.dialog.confirmed.emit()
		break
	_check(app.screen == Main.Screen.MENU and app.session == null and app.continue_button.disabled
		and app.profile.snapshot() == PlayerProfile.new().snapshot(),
		"Settings reset returns to the fresh welcome")
	app.free()
	app = _launch()
	_check(app.profile.snapshot() == PlayerProfile.new().snapshot() and app.continue_button.disabled
		and _contents("settings") == settings, "A reload stays fresh and retains application settings")
	app.free()


func _check_completion_retry() -> void:
	var records := Records.new(_directory)
	var profile := PlayerProfile.new()
	var persistence := WordcraftPersistence.new(_directory)
	persistence.load_profile(profile)
	var attempt := CampaignAttempt.new()
	var run := Fixture.alternate_session()
	persistence.save_campaign(run, attempt)
	var checkpoint := _contents("campaign")
	run.start_wave()
	run.combat.core = 0
	run.step()
	var result := attempt.complete(run)
	var staging := _directory.path_join("profile.json.tmp")
	DirAccess.make_dir_absolute(staging)
	persistence.record_completion(profile, attempt, result)
	_check(_contents("campaign") == checkpoint and not persistence.profile_feedback.is_empty()
		and records.read_record("completion-" + attempt.id, 1).has("data"),
		"A failed profile write preserves the checkpoint and a recoverable result")
	var replacement := CampaignAttempt.new()
	persistence.save_campaign(Fixture.opening_session(), replacement)
	DirAccess.remove_absolute(staging)
	profile = PlayerProfile.new()
	persistence = WordcraftPersistence.new(_directory)
	persistence.load_profile(profile)
	_check(profile.campaigns.has(attempt.id) and persistence.load_campaign(_corpus, profile) != null
		and persistence.loaded_attempt.id == replacement.id, "Recovery preserves a newer campaign checkpoint")
	persistence.record_completion(profile, attempt, result)
	_check(persistence.load_campaign(_corpus, profile) != null and persistence.loaded_attempt.id == replacement.id,
		"Replaying a completion cannot clear an unrelated checkpoint")


func _check_daily() -> void:
	var directory := _directory.path_join("daily")
	var records := Records.new(directory)
	var store := WordcraftPersistence.new(directory)
	var profile := PlayerProfile.new()
	var corpus := PlayableCorpus.new()
	for seed: String in DailyChallenge.SEEDS:
		_check(corpus.seed_word(seed) == seed, "Curated seed is playable: %s" % seed)
	var dates := ["2023-12-31", "2024-01-01", "2024-02-29", "2024-03-01", "2026-12-10"]
	var seeds := ["QUARTZ", "ORCHID", "QUARTZ", "ORCHID", "HONEYCOMB"]
	for i: int in dates.size():
		var challenge := DailyChallenge.new(dates[i])
		_check(DailyChallenge.valid_date(challenge.date) and challenge.seed == seeds[i]
			and challenge.length == Generator.generate(challenge.seed).level.wave_count,
			"Date selects a stable, generated challenge")
	_check(not DailyChallenge.valid_date("2100-02-29") and DailyChallenge.valid_date("2000-02-29")
		and not DailyChallenge.valid_date("2026-04-31") and not DailyChallenge.valid_date("2026/04/01"),
		"Calendar validation includes Gregorian leap years")
	var midnight := Time.get_unix_time_from_datetime_string("2024-02-29T00:00:00")
	_check(Time.get_date_string_from_unix_time(int(midnight) - 1) == "2024-02-28"
		and Time.get_date_string_from_unix_time(int(midnight)) == "2024-02-29",
		"UTC date changes at midnight")

	var run := Fixture.opening_session()
	var legacy := CampaignAttempt.new()
	store.save_campaign(run, legacy)
	_check(store.load_campaign(_corpus) != null and store.loaded_attempt.id == legacy.id
		and store.loaded_attempt.daily.is_empty(), "Current checkpoints retain ordinary identity")
	profile.discover("TEA", "tower", legacy.id, 1)
	var old_profile := profile.snapshot()
	old_profile.erase("official")
	records.write_record("profile", 1, old_profile)
	profile = PlayerProfile.new()
	store.load_profile(profile)
	_check(not store.profile_locked and profile.discoveries.has("TEA") and profile.official.is_empty(),
		"Version 1 profile retains discoveries and starts without participation")

	var official := CampaignAttempt.new()
	official.daily = {"date": "2024-02-29", "ruleset": DailyChallenge.RULESET, "official": true}
	run = _daily_run(corpus, official)
	var checkpoint_staging := directory.path_join("campaign.json.tmp")
	DirAccess.make_dir_absolute(checkpoint_staging)
	_check(not store.save_campaign(run, official) and profile.official.is_empty()
		and store.load_campaign(corpus) != null and store.loaded_attempt.id == legacy.id,
		"Failed initialization preserves the previous checkpoint and official eligibility")
	DirAccess.remove_absolute(checkpoint_staging)
	_check(store.save_campaign(run, official), "Official initialization stages a restorable checkpoint")
	var staging := directory.path_join("profile.json.tmp")
	DirAccess.make_dir_absolute(staging)
	_check(not store.register_official(profile, official) and profile.official.is_empty(),
		"Failed profile registration leaves no consumed opportunity")
	DirAccess.remove_absolute(staging)
	var app := MAIN_SCENE.instantiate() as Main
	app.corpus = corpus
	app.persistence = WordcraftPersistence.new(directory)
	root.add_child(app)
	app._show_daily()
	_check(app._active_attempt().id == official.id, "Older daily remains available on today's screen")
	app._resume()
	_check(app.attempt.id == official.id and app.attempt.daily == official.daily
		and app.profile.official_id("2024-02-29") == official.id, "Interrupted start recovers across UTC dates")
	var duplicate := CampaignAttempt.new()
	duplicate.daily = official.daily
	_check(not app.persistence.register_official(app.profile, duplicate), "One official attempt per date")
	app._restart()
	_check(app.dialog.dialog_text.contains("official attempt"), "Restart confirms official abandonment")
	app.dialog.confirmed.emit()
	_check(app.attempt.id != official.id and not app.attempt.is_official() and app.attempt.daily.date == "2024-02-29"
		and app.profile.official_id("2024-02-29") == official.id and app.profile.campaigns.is_empty(),
		"Restart abandons the official attempt and starts practice with a fresh ID")
	_check(store.load_campaign(corpus, app.profile) != null and store.loaded_attempt.id == app.attempt.id
		and not store.loaded_attempt.is_official(), "Practice replacement survives reload")
	var screen := DailyScreen.new()
	app.add_child(screen)
	screen.populate(DailyChallenge.new("2024-02-29"), app.profile, app.attempt, true,
		Callable(), Callable(), Callable(), false)
	var texts := PackedStringArray()
	for child: Node in screen.find_children("*", "Label", true, false):
		texts.append((child as Label).text)
	_check(texts.has("Official attempt abandoned"), "Daily screen displays abandonment after a practice restart")
	app.free()

	var fresh := MAIN_SCENE.instantiate() as Main
	fresh.corpus = corpus
	root.add_child(fresh)
	var today := DailyChallenge.new(DailyChallenge.utc_date())
	fresh._choose_daily(today, false)
	var standard := fresh.session.build_snapshot()
	fresh.free()
	var advanced := MAIN_SCENE.instantiate() as Main
	advanced.corpus = corpus
	Fixture.win(advanced.profile, "TRAMPOLINE")
	advanced.profile.passive = "Workshop"
	root.add_child(advanced)
	advanced._choose_daily(today, false)
	_check(advanced.session.build_snapshot() == standard and advanced.session.config.mode == "practice"
		and advanced.profile.passive == "Workshop", "Daily ignores progress and preserves loadout preferences")
	advanced.free()

	# Recover an official result with only its receipt and old checkpoint on disk.
	official = CampaignAttempt.new()
	official.daily = {"date": "2024-03-01", "ruleset": DailyChallenge.RULESET, "official": true}
	run = _daily_run(corpus, official)
	store.save_campaign(run, official)
	run.start_wave()
	run.combat.core = 0
	run.step()
	var result := official.complete(run)
	records.write_record("completion-" + official.id, 1, result)
	profile = PlayerProfile.new()
	store.load_profile(profile)
	_check(store.load_campaign(corpus, profile) == null and profile.official_id("2024-03-01") == official.id
		and profile.statistics().defeats == 1 and profile.discoveries.has("TEA"),
		"Completion receipt recovers official history and suppresses stale Continue")
	store.load_profile(profile)
	_check(profile.statistics().completed == 1, "Reload deduplicates the official completion")
	var share := ResultShare.format(result)
	_check(share.begins_with("WORDCRAFT DAILY · 2024-03-01 / v%d · Official\n" % DailyChallenge.RULESET)
		and share.contains("Defeat · 0/") and share.contains("Core: 0/") and not share.contains(official.id),
		"Share text identifies challenge, result and designation without attempt ID")
	_check(ResultShare.format(legacy.complete(run)).begins_with("WORDCRAFT CAMPAIGN\n")
		and ResultShare.format(official.practice().complete(run)).contains("· Practice\n"),
		"Share text covers ordinary campaigns and practice")


func _daily_run(corpus: PlayableCorpus, identity: CampaignAttempt) -> GameSession:
	var word := DailyChallenge.new(identity.daily.date).seed
	var level := Generator.generate(word).level
	var setup := CampaignConfig.create(corpus, word, word, CampaignConfig.STANDARD, level.balance, "official")
	return GameSession.new(level, corpus, true, setup)

func _check_checkpoint_migration() -> void:
	var directory := _directory.path_join("migration")
	var records := Records.new(directory)
	var store := WordcraftPersistence.new(directory)
	var app := MAIN_SCENE.instantiate() as Main
	var run := Fixture.alternate_session()
	var id := CampaignAttempt.new()
	Fixture.place(run, "TEA", Vector2i.ZERO)
	Fixture.place(run, "EAT", Vector2i.RIGHT)
	Fixture.place(run, "ART", Vector2i.RIGHT * 2)
	run.towers[0].cooldowns[0] = 0.125
	var base := run.build_snapshot()
	_check(DailyChallenge.RULESET == 12 and CampaignBalance.DEFAULT == "tiers-v11",
		"Daily and ordinary games use the released balance")
	var v11 := Generator.generate("FIRE", CampaignBalance.parse("tiers-v11")).level
	var setup11 := CampaignConfig.restore(run.corpus, "FIRE", "FIRE", CampaignConfig.STANDARD,
		v11.balance, "campaign")
	var current := GameSession.new(v11, run.corpus, true, setup11).build_snapshot()
	records.write_record("campaign", 4, {
		"attempt": id.id, "daily": {}, "ruleset": 11, "build": current})
	var migrated11 := store.load_campaign(run.corpus)
	_check(migrated11 != null, "Ordinary v11 resume " + store.campaign_feedback)
	var v10 := Generator.generate("FIRE", CampaignBalance.parse("tiers-v10")).level
	var old_setup := CampaignConfig.restore(run.corpus, "FIRE", "FIRE", CampaignConfig.STANDARD,
		v10.balance, "campaign")
	var old_run := GameSession.new(v10, run.corpus, true, old_setup)
	_check(store.save_campaign(old_run, id), "Save a campaign from before influence")
	var before := store.load_campaign(run.corpus)
	_check(before and before.level.balance.random_racks and not before.elemental_rules.influence,
		"Restored v10 keeps its rack rules without influence")
	var v9 := Generator.generate("FIRE", CampaignBalance.parse("tiers-v9")).level
	var setup := CampaignConfig.restore(run.corpus, "FIRE", "FIRE", CampaignConfig.STANDARD,
		v9.balance, "campaign")
	var prior := GameSession.new(v9, run.corpus, true, setup)
	_check(store.save_campaign(prior, id), "Save prior rack rules")
	var restored := store.load_campaign(run.corpus)
	_check(restored != null and restored.level.balance.spec == "tiers-v9"
		and restored.rng.state == prior.rng.state, "Continue v9 with its original rack stream")
	var old := Generator.generate("FIRE", CampaignBalance.parse("development-v7")).level
	var historical := GameSession.new(old, run.corpus).build_snapshot()
	historical.erase("mode")
	historical.erase("opening")
	historical.buff = "Workshop"
	records.write_record("campaign", 4, {"attempt": id.id, "daily": {}, "ruleset": 7, "build": historical})
	var resumed := store.load_campaign(run.corpus)
	_check(resumed != null and resumed.config.opening == "FIRE" and resumed.buff == "Workshop"
		and store.save_campaign(resumed, id) and store.load_campaign(run.corpus).restart().buff == "Workshop",
		"Continue retains a v7 campaign, its schedule and its passive")
	var previous := base.duplicate(true)
	previous.level.erase("balance")
	records.write_record("campaign", 4, {"attempt": id.id, "daily": {}, "ruleset": 3, "build": previous})
	_check(store.load_campaign(run.corpus) == null and store.campaign_feedback.contains("ruleset"),
		"Retire pre-patch builds using the same wire format")
	var custom := GameSession.new(GameSession.DefaultLevel.create(CampaignBalance.parse("escalation-v4:first=1")), run.corpus)
	_check(not store.save_campaign(custom, id), "Experimental checkpoints stay out of player storage")
	for tower: Dictionary in base.towers:
		tower.cooldowns = tower.cooldowns.values()
	records.write_record("campaign", 3, {"attempt": id.id, "daily": {}, "build": base})
	var migrated := store.load_campaign(run.corpus)
	_check(migrated == null and store.campaign_feedback.contains("ruleset"),
		"Ordinary legacy checkpoints retire even without upgrades")

	Fixture.upgrade(run, "GOLDEN", Vector2i.ZERO)
	var upgraded := run.build_snapshot()
	for tower: Dictionary in upgraded.towers:
		tower.cooldowns = tower.cooldowns.values()
	records.write_record("campaign", 3, {"attempt": id.id, "daily": {}, "build": upgraded})
	var profile := PlayerProfile.new()
	var earlier := CampaignAttempt.new()
	profile.discover("TEA", "tower", earlier.id, 100)
	_check(store.load_campaign(run.corpus, profile) == null and store.campaign_feedback.contains("ruleset"),
		"Legacy upgraded checkpoints retire with new-run feedback")
	_check(profile.discoveries.TEA.tower.at == 100 and profile.discoveries.TEA.upgrade.attempt == earlier.id
		and profile.discoveries.TEA.board.at == null and profile.discoveries.GOLDEN.upgrade.at == null
		and profile.discoveries.GOLDEN.upgrade.attempt == id.id,
		"Recovery fills committed roles without changing provenance or inventing dates")
	var readback := PlayerProfile.new()
	store.load_profile(readback)
	_check(not store.profile_locked and readback.counts() == profile.counts()
		and readback.discoveries.TEA.tower.at == 100
		and readback.discoveries.GOLDEN.upgrade == profile.discoveries.GOLDEN.upgrade,
		"Recovered discovery roles survive reload")

	var daily := CampaignAttempt.new()
	daily.daily = {"date": "2024-02-29", "ruleset": 2, "official": true}
	records.write_record("campaign", 3, {"attempt": daily.id, "daily": daily.daily, "build": base})
	_check(store.load_campaign(run.corpus, readback) == null and store.campaign_feedback.contains("ruleset"),
		"Historical daily checkpoints retire even when their build has no upgrades")
	_check(daily.practice().daily.ruleset == DailyChallenge.RULESET, "Practice uses current rules")

	store.save_campaign(run, id)
	app.corpus = run.corpus
	app.persistence = store
	root.add_child(app)
	app._resume()
	var staging := directory.path_join("campaign.json.tmp")
	DirAccess.make_dir_absolute(staging)
	var active := app.session
	app._begin_campaign(active.restart())
	_check(app.session == active and app.attempt.id == id.id and not store.campaign_feedback.is_empty(),
		"Failed checkpoint replacement keeps the live campaign and identity")
	DirAccess.remove_absolute(staging)
	app._begin_campaign(active.restart())
	_check(app.session != active and app.attempt.id != id.id, "Replacement succeeds after storage recovers")
	app.free()

func _check_progression() -> void:
	var player := PlayerProfile.new()
	var rules := CampaignBalance.new()
	var daily := {"date": "2024-02-29", "ruleset": 7, "official": true}
	Fixture.win(player, "TRAMPOLINE", daily)
	Fixture.win(player, "POISON", daily.merged({"official": false}, true))
	var progress := Progression.new(player, _corpus)
	_check(progress.level == 1 and progress.mastered.is_empty(), "Daily and practice victories grant no mastery")
	_check(CampaignConfig.create(_corpus, "FIRE", "FIRE", "Shorthand", rules, "campaign", progress) == null
		and CampaignConfig.create(_corpus, "RAT", "RAT", "Workshop", rules, "campaign", progress) == null
		and CampaignConfig.create(_corpus, "RAT", "TEA", "Shorthand", rules, "campaign", progress) == null,
		"Configuration enforces tier, passive and opening eligibility")
	for word: String in ["TEA", "TEA", "RAT", "FIST"]:
		Fixture.win(player, word)
	var old := player.snapshot()
	old.erase("openings")
	old.erase("passive")
	var directory := _directory.path_join("progression")
	var records := Records.new(directory)
	records.write_record("profile", 2, old)
	var store := WordcraftPersistence.new(directory)
	player = PlayerProfile.new()
	store.load_profile(player)
	progress = Progression.new(player, _corpus)
	_check(progress.level == 3 and progress.mastered == ["FIST", "RAT", "TEA"] and "Patron" in progress.unlocked,
		"Historical wins count once per spelling")
	_check(CampaignConfig.create(_corpus, "RAT", "FIST", "Workshop", rules, "campaign", progress) == null
		and CampaignConfig.create(_corpus, "RAT", "TEA", "Shorthand", rules, "practice") == null
		and CampaignConfig.create(_corpus, "RAT", "RAT", "Workshop", rules, "official") == null,
		"Reject wrong lengths and customized daily attempts")
	var id := CampaignAttempt.new().id
	for index in 12:
		player.discover(Fixture.WORDS[index], "tower", id, 100)
	_check("Crosswords" in Progression.new(player, _corpus).unlocked
		and "Crosswords" not in Progression.new(player, _corpus, id).unlocked, "Discovery threshold survives resume")
	var app := MAIN_SCENE.instantiate() as Main
	app.corpus = _corpus
	app.persistence = store
	root.add_child(app)
	app._show_seed("ART")
	app.seed_selection.opening.select(1)
	app.seed_selection.passive.select(1)
	app.seed_selection._submit()
	var rack := app.session.rack
	app.free()
	player = PlayerProfile.new()
	store.load_profile(player)
	var restored := store.load_campaign(_corpus, player)
	_check(player.openings["3"] == "TEA" and player.passive == "Workshop" and restored.rack == rack
		and restored.restart().rack == rack and restored.buff == "Workshop", "Committed preferences and frozen checkpoint survive reload")
	var broken := restored.build_snapshot()
	broken.opening = "FIST"
	_check(GameSession.from_build_snapshot(broken, _corpus) == null, "Malformed opening is rejected")
