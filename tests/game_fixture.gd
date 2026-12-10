extends RefCounted

const Session := preload("res://src/session.gd")
const CombatRuntime := preload("res://src/combat.gd")
const Level := preload("res://src/level_definition.gd")
const LEGACY_CATALOG := "res://tests/fixtures/catalog_v1.json"
const LEGACY_DICTIONARY := "res://tests/fixtures/dictionary_v1.txt"

const WORDS := [
	"FIRE", "STONE", "FIST", "RAT", "RAFT", "AIM", "TEA", "EAT", "OAR", "ART",
	"TRAMPOLINE", "TRAMPOLINES", "POISON", "FART", "ICE", "STORM", "ARROW",
	"BANK", "MINT", "THIEF", "BOUNTY", "HARVEST", "METRONOME", "COACH", "LOOKOUT",
	"RHYTHM", "GOLDEN", "RAPID",
]

static func opening_session() -> Session:
	return Session.new(null, PackedStringArray(WORDS))

static func alternate_level() -> Level:
	var waves: Array[Level.Wave] = [
		Level.Wave.new(3, 0.4, PackedStringArray(["runner"]), PackedFloat64Array([1.0]), 0.8, 1.2),
		Level.Wave.new(4, 0.4, PackedStringArray(["tank", "standard"]), PackedFloat64Array([0.5, 1.0]),
			1.0, 1.0, {"tank": 2.0}),
	]
	var routes: Array[Array] = [
		[Vector2i(0, 1), Vector2i(3, 1), Vector2i(3, 4)],
		[Vector2i(0, 6), Vector2i(4, 6), Vector2i(4, 3)],
		[Vector2i(7, 12), Vector2i(7, 8)],
	]
	return Level.create(Vector2i(8, 13), routes, waves, 9, "TEARAT", 73)

static func alternate_session() -> Session:
	return Session.new(alternate_level(), PackedStringArray(WORDS))

static func create_session(letters := "", coins := 0) -> Session:
	var session := opening_session()
	configure(session, letters, coins)
	return session

static func configure(session: Session, letters: String, coins := 0) -> void:
	session.rack = letters
	session.coins = coins

static func place(session: Session, word: String, cell: Vector2i) -> String:
	session.rack = word
	return session.place(word, cell)

static func upgrade(session: Session, word: String, cell: Vector2i, slot := -1) -> String:
	session.rack = word
	return session.upgrade(word, cell, slot)

static func stationary_enemy(route: PackedVector2Array, progress: float, hp := 100.0) -> CombatRuntime.Enemy:
	var enemy := CombatRuntime.Enemy.new()
	enemy.route = route
	enemy.progress = progress
	enemy.hp = hp
	enemy.max_hp = hp
	enemy.speed = 0.0
	enemy.sync_position()
	return enemy

static func spawn_enemy(combat: CombatRuntime, route: PackedVector2Array, progress: float,
		hp := 100.0) -> CombatRuntime.Enemy:
	var enemy := stationary_enemy(route, progress, hp)
	combat.enemies.append(enemy)
	return enemy

static func advance(session: Session, ticks := 1) -> bool:
	for tick in ticks:
		if session.step():
			return true
	return false

static func catalog_session(catalog_path: String, dictionary_path: String) -> Session:
	return Session.new(null, PackedStringArray(), catalog_path, dictionary_path)

static func generated_session(level: Level) -> Session:
	var words := PackedStringArray(WORDS)
	if level.seed_word not in words:
		words.append(level.seed_word)
	return Session.new(level, words)
