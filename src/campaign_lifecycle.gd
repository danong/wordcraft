class_name CampaignLifecycle
extends RefCounted

signal completed

var session: GameSession
var attempt: CampaignAttempt
var profile: PlayerProfile
var persistence: WordcraftPersistence
var changes := Progression.Changes.new()
var _initial: Progression

func _init(run: GameSession, identity: CampaignAttempt, player: PlayerProfile, store: WordcraftPersistence) -> void:
	session = run
	attempt = identity
	profile = player
	persistence = store
	_initial = Progression.new(player, run.corpus, identity.id)
	session.finished.connect(_complete_campaign, CONNECT_ONE_SHOT)
	session.checkpoint_requested.connect(_checkpoint_campaign)
	session.words_committed.connect(record_words)
	session.combat.reacted.connect(_reaction)

func _reaction(event: Combat.Reaction) -> void:
	if profile.reactions.has(event.id):
		return
	profile.reactions[event.id] = {"at": PlayerProfile.now(), "attempt": attempt.id}
	if persistence:
		persistence.retry_profile(profile, true)
	session.reaction_discovered.emit(event)

func _checkpoint_campaign() -> void:
	if persistence != null:
		persistence.retry_profile(profile)
		persistence.save_campaign(session, attempt)

func _complete_campaign() -> void:
	if persistence != null:
		persistence.record_completion(profile, attempt, attempt.complete(session))
	elif not profile.campaigns.has(attempt.id):
		profile.campaigns[attempt.id] = attempt.complete(session)
	changes = _initial.changes(Progression.new(profile, session.corpus))
	completed.emit()

func record_words(tower: String, upgrade: String, board: PackedStringArray) -> void:
	var changed := false
	var timestamp := PlayerProfile.now()
	if not tower.is_empty():
		changed = profile.discover(tower, "tower", attempt.id, timestamp)
		if session.level.balance.elemental:
			var delivery := GameSession.ElementRules.delivery_for(tower)
			profile.placements[delivery] = int(profile.placements.get(delivery, 0)) + 1
			for placed in session.towers:
				var special := placed.configuration.behaviors[0].behavior.special
				if not special.is_empty():
					profile.secrets[special] = true
			changed = true
		else:
			changed = profile.discover(tower, "upgrade", attempt.id, timestamp) or changed
	if not upgrade.is_empty():
		changed = profile.discover(upgrade, "upgrade", attempt.id, timestamp) or changed
	for word: String in board:
		changed = profile.discover(word, "board", attempt.id, timestamp) or changed
	if persistence != null:
		persistence.retry_profile(profile, changed)
