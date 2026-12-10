extends RefCounted

const Session := preload("res://src/session.gd")
const CombatRuntime := preload("res://src/combat.gd")
const LEGACY_CATALOG := "res://tests/fixtures/catalog_v1.json"
const LEGACY_DICTIONARY := "res://tests/fixtures/dictionary_v1.txt"

const WORDS := [
	"FIRE", "STONE", "FIST", "RAT", "RAFT", "AIM", "TEA", "EAT", "OAR", "ART",
	"TRAMPOLINE", "TRAMPOLINES", "POISON", "FART", "ICE", "STORM", "ARROW",
	"BANK", "MINT", "THIEF", "BOUNTY", "HARVEST", "METRONOME", "COACH", "LOOKOUT",
	"RHYTHM", "GOLDEN", "RAPID",
]

static func opening_session() -> Session:
	return Session.new(42, PackedStringArray(WORDS))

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
	return Session.new(42, PackedStringArray(), catalog_path, dictionary_path)
