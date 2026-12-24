extends RefCounted

const Session := preload("res://src/session.gd")
const CombatRuntime := preload("res://src/combat.gd")
const Level := preload("res://src/level_definition.gd")

const WORDS := [
	"FIRE", "STONE", "FIST", "RAT", "RAFT", "AIM", "TEA", "EAT", "OAR", "ART",
	"TRAMPOLINE", "TRAMPOLINES", "POISON", "FART", "ICE", "STORM", "ARROW",
	"BANK", "MINT", "THIEF", "BOUNTY", "HARVEST", "METRONOME", "COACH", "LOOKOUT",
	"RHYTHM", "GOLDEN", "RAPID",
]

static func authored_level() -> Level:
	return Session.DefaultLevel.create(CampaignBalance.new())

static func equipped_session() -> Session:
	var level := Session.DefaultLevel.create(CampaignBalance.new())
	return Session.new(level, local_corpus(), true, CampaignConfig.authored(level, "Shorthand"))

static func opening_session() -> Session:
	return Session.new(authored_level(), local_corpus())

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
	return Level.create(Vector2i(8, 13), routes, waves, 9, "TEARAT", 73, {}, -1, -1, "",
		CampaignBalance.new())

static func alternate_session() -> Session:
	return Session.new(alternate_level(), local_corpus())

static func create_session(letters := "", ink := 0) -> Session:
	var session := opening_session()
	configure(session, letters, ink)
	return session

static func configure(session: Session, letters: String, ink := 0) -> void:
	session.rack = letters
	session.ink = ink

static func place(session: Session, word: String, cell: Vector2i) -> String:
	session.rack = word
	return session.place(word, cell)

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

static func local_corpus(words: Array = WORDS) -> PlayableCorpus:
	var ranks: Dictionary[String, float] = {}
	for word: String in words:
		ranks[word] = 0.0
	return PlayableCorpus.new(ranks)

static func generated_session(level: Level) -> Session:
	var words := WORDS.duplicate()
	if level.seed_word not in words:
		words.append(level.seed_word)
	return Session.new(level, local_corpus(words))

static func attack_definition(row: Dictionary) -> TowerDefinition:
	var definition := TowerDefinition.new()
	definition.word = row.get("word", "")
	definition.score = int(row.get("score", 5))
	var behavior := GameplayBehavior.new()
	behavior.targeting = GameplayBehavior.Targeting.NEAREST_ENEMY
	behavior.delivery = row.get("delivery", "projectile")
	behavior.effects.assign(row.get("effects", ["physical"]))
	var modifier: String = row.get("modifier", "")
	behavior.piercing = modifier == "pierce"
	var overrides := behavior.overrides
	overrides.damage = float(row.get("damage", NAN))
	overrides.interval = float(row.get("interval", NAN))
	overrides.reach = float(row.get("range", NAN))
	overrides.radius = float(row.get("radius", NAN))
	overrides.duration = float(row.get("duration", NAN))
	overrides.critical = float(row.get("critical", NAN))
	if modifier == "critical":
		if is_nan(overrides.critical):
			overrides.critical = 0.30
		if is_nan(overrides.reach):
			overrides.reach = 3.42 + minf(0.65, definition.score * 0.032)
	if modifier == "spread":
		behavior.secondary = GameplayBehavior.new()
		behavior.secondary.trigger = GameplayBehavior.Trigger.ON_HIT
		behavior.secondary.hit_condition = GameplayBehavior.HitCondition.PRIMARY_ALREADY_POISONED
		behavior.secondary.targeting = GameplayBehavior.Targeting.NEARBY_ENEMIES
		behavior.secondary.effects.assign(["poison"])
		behavior.secondary.overrides.radius = 1.25
		behavior.secondary.overrides.intensity = 0.55
	definition.behaviors.append(behavior)
	return definition


static func win(profile: PlayerProfile, word: String, daily := {}) -> void:
	profile.campaigns[CampaignAttempt.new().id] = {"seed": word, "score": Session.score(word),
		"length": word.length(), "result": "won", "cleared": word.length(), "core": 1,
		"initial": 10, "at": 100, "towers": 1, "daily": daily}
