class_name WordcraftPersistence
extends RefCounted

const Records := preload("res://src/local_records.gd")
const Values := preload("res://src/snapshot_values.gd")
const SETTINGS_VERSION := 1
const CAMPAIGN_VERSION := 4
const PROFILE_VERSION := 2
const COMPLETION_VERSION := 1
const COMPLETION_PREFIX := "completion-"

signal feedback_changed
signal official_readback(confirmed: bool)

var _readback_callback: JavaScriptObject

var settings_feedback := ""
var campaign_feedback := ""
var browser_feedback := ""
var profile_feedback := ""
var profile_locked := false
var loaded_attempt: CampaignAttempt
var _pending: Dictionary[String, Dictionary] = {}
var _recovery_unstaged: Dictionary[String, bool] = {}
var _profile_dirty := false
var _records: Records
var _preferences: Records

func _init(directory := "user://records-v9") -> void:
	_records = Records.new(directory)
	_preferences = Records.new("user://records") if directory == "user://records-v9" else _records

func load_settings(settings: ApplicationSettings) -> void:
	settings_feedback = ""
	var result := _preferences.read_record("settings", SETTINGS_VERSION)
	if result.has("error"):
		settings_feedback = "Settings storage is %s. Change a setting to save new preferences." % result.error
		return
	var data: Dictionary = result.get("data", {})
	var speed: Variant = data.get("speed", ApplicationSettings.Speed.NORMAL)
	var motion: Variant = data.get("reduced_motion", false)
	if not Values.integer(speed, ApplicationSettings.Speed.NORMAL, ApplicationSettings.Speed.QUADRUPLE) or not motion is bool:
		settings_feedback = "Saved settings are invalid. Change a setting to save new preferences."
		return
	settings.speed = int(speed) as ApplicationSettings.Speed
	settings.reduced_motion = motion

func save_settings(settings: ApplicationSettings) -> void:
	var result := _preferences.write_record("settings", SETTINGS_VERSION,
		{"speed": settings.speed, "reduced_motion": settings.reduced_motion})
	settings_feedback = "" if result == OK else "Settings could not be saved. Check local storage permissions."
	feedback_changed.emit()

func load_profile(profile: PlayerProfile) -> void:
	var read := _records.read_record("profile", PROFILE_VERSION, [1])
	profile_locked = read.has("error") or (read.has("data") and not profile.restore(read.data))
	profile_feedback = "Player profile could not be loaded. Reset it in Statistics to enable saving." if profile_locked else ""
	for name: String in _records.names_with_prefix(COMPLETION_PREFIX):
		var id := name.trim_prefix(COMPLETION_PREFIX)
		var pending := _records.read_record(name, COMPLETION_VERSION)
		if not PlayerProfile.valid_id(id) or not PlayerProfile.valid_result(pending.get("data")):
			profile_feedback = "A campaign completion recovery record could not be read."
			continue
		if profile.campaigns.has(id):
			_records.clear_record(name)
		else:
			_pending[id] = pending.data
	var expanded := false
	for word: String in profile.discoveries:
		var roles: Dictionary = profile.discoveries[word]
		if roles.has("tower") and profile.placements.is_empty():
			expanded = profile.discover(word, "upgrade", roles.tower.attempt, roles.tower.at) or expanded
	retry_profile(profile, expanded)

func reset_profile(profile: PlayerProfile, fresh_start := false) -> bool:
	if fresh_start:
		var records := _records.names_with_prefix(COMPLETION_PREFIX)
		records.append("campaign")
		for record in records:
			if _records.clear_record(record) != OK:
				profile_feedback = "Player profile could not be reset."
				feedback_changed.emit()
				return false
	var empty := PlayerProfile.new()
	if _records.write_record("profile", PROFILE_VERSION, empty.snapshot()) != OK:
		profile_feedback = "Player profile could not be reset."
		feedback_changed.emit()
		return false
	profile_locked = false
	profile_feedback = ""
	profile.restore(empty.snapshot())
	if fresh_start:
		_pending.clear()
		_recovery_unstaged.clear()
		loaded_attempt = null
		campaign_feedback = ""
	_profile_dirty = false
	feedback_changed.emit()
	return true

func retry_profile(profile: PlayerProfile, changed := false) -> void:
	_profile_dirty = _profile_dirty or changed
	for id: String in _recovery_unstaged.keys():
		if _records.write_record(COMPLETION_PREFIX + id, COMPLETION_VERSION, _pending[id]) == OK:
			_recovery_unstaged.erase(id)
	for id: String in _pending:
		if not profile.campaigns.has(id):
			profile.campaigns[id] = _pending[id]
			_profile_dirty = true
	if profile_locked or not _profile_dirty:
		return
	if _records.write_record("profile", PROFILE_VERSION, profile.snapshot()) != OK:
		profile_feedback = "Player profile could not be saved. Recent discoveries and results are pending."
	else:
		_profile_dirty = false
		profile_feedback = ""
		_recovery_unstaged.clear()
		for id: String in _pending:
			if not OS.has_feature("web"):
				_records.clear_record(COMPLETION_PREFIX + id)
		_pending.clear()
	feedback_changed.emit()

func record_completion(profile: PlayerProfile, attempt: CampaignAttempt, result: Dictionary) -> void:
	if not profile.campaigns.has(attempt.id):
		_pending[attempt.id] = result
		if _records.write_record(COMPLETION_PREFIX + attempt.id, COMPLETION_VERSION, result) != OK:
			_recovery_unstaged[attempt.id] = true
	retry_profile(profile)
	# On Web, leave the recovery file independently of the next campaign checkpoint.
	if not OS.has_feature("web") and not _pending.has(attempt.id):
		var checkpoint := _records.read_record("campaign", CAMPAIGN_VERSION, [1, 2, 3])
		if checkpoint.has("data") and _checkpoint_id(checkpoint) == attempt.id:
			clear_campaign()

func _checkpoint_id(record: Dictionary) -> Variant:
	return JSON.stringify(record.data, "", true, true).sha256_text() if record.version == 1 else record.data.get("attempt")

func can_register_official() -> bool:
	return not profile_locked and browser_feedback.is_empty() and _records.available()

func register_official(profile: PlayerProfile, attempt: CampaignAttempt) -> bool:
	var date: String = attempt.daily.date
	var registered := profile.official_id(date)
	if not registered.is_empty():
		return registered == attempt.id
	if can_register_official():
		profile.official[date] = {"id": attempt.id, "ruleset": attempt.daily.ruleset}
		if _records.write_record("profile", PROFILE_VERSION, profile.snapshot()) == OK:
			return true
		profile.official.erase(date)
	profile_feedback = "Official participation could not be saved. You can play a practice attempt."
	feedback_changed.emit()
	return false

func confirm_official(attempt: CampaignAttempt) -> bool:
	if not OS.has_feature("web"):
		return true
	var browser := JavaScriptBridge.get_interface("window")
	if browser.wordcraftOfficialSaved == null:
		return false
	_readback_callback = JavaScriptBridge.create_callback(_official_readback_done)
	browser.wordcraftOfficialSaved(_records.absolute_directory(), attempt.daily.date, attempt.id).then(
		_readback_callback, _readback_callback)
	var confirmed: bool = await official_readback
	_readback_callback = null
	if not confirmed:
		profile_feedback = "Browser storage did not confirm the official start. Retry or play practice."
		feedback_changed.emit()
	return confirmed

func _official_readback_done(args: Array) -> void:
	official_readback.emit(not args.is_empty() and args[0] is bool and args[0])

func load_campaign(corpus: PlayableCorpus, profile: PlayerProfile = null) -> GameSession:
	campaign_feedback = ""
	loaded_attempt = null
	var result := _records.read_record("campaign", CAMPAIGN_VERSION, [1, 2, 3])
	if result.has("error"):
		campaign_feedback = "Campaign save is %s. Start a new run to create a checkpoint." % result.error
		return null
	if not result.has("data"):
		return null
	var data: Dictionary = result.data
	var snapshot: Variant = data if result.version == 1 else data.get("build")
	var id: Variant = _checkpoint_id(result)
	var daily: Variant = data.get("daily", {})
	if not snapshot is Dictionary or not PlayerProfile.valid_id(id) or not CampaignAttempt.valid_daily(daily):
		campaign_feedback = "Campaign metadata is invalid."
		return null
	var completed := _pending.has(id) or (profile != null and profile.campaigns.has(id))
	if not completed and profile != null and daily.get("official", false):
		var registered := profile.official_id(daily.date)
		if not registered.is_empty() and registered != id:
			clear_campaign()
			return null
	var legacy_schema: bool = result.version < CAMPAIGN_VERSION
	var ruleset: Variant = daily.get("ruleset", 2) if legacy_schema else data.get("ruleset")
	var run := GameSession.from_build_snapshot(snapshot, corpus, legacy_schema)
	if profile != null and run != null:
		retry_profile(profile, _recover_discoveries(run, profile, id))
	if completed:
		clear_campaign()
		return null
	if run == null or not Values.integer(ruleset, 1, 2147483647):
		campaign_feedback = "Campaign could not be restored. Start a new run to create a checkpoint."
		return null
	var incompatible: bool = ruleset != GameSession.RULESET or daily.get("ruleset", ruleset) != ruleset
	incompatible = incompatible or run.level.balance.spec != CampaignBalance.DEFAULT
	var previous: bool = ruleset == 7 and daily.is_empty() and run.level.balance.spec == CampaignBalance.DEVELOPMENT
	previous = previous or (ruleset == 11 and daily.is_empty()
		and run.level.balance.spec == CampaignBalance.INFLUENCE)
	previous = previous or (ruleset == 10 and daily.is_empty()
		and run.level.balance.spec == CampaignBalance.RANDOM_RACKS)
	previous = previous or (ruleset == 9 and daily.is_empty()
		and run.level.balance.spec == CampaignBalance.ELEMENTAL)
	previous = previous or (ruleset == 8 and daily.is_empty() and run.level.balance.spec == CampaignBalance.TIERS)
	if incompatible and not previous:
		campaign_feedback = "This checkpoint uses a different combat ruleset. Start a new run to play under the current rules."
		return null
	if not _matches_attempt(run, daily):
		campaign_feedback = "Campaign loadout does not match the attempt."
		return null
	loaded_attempt = CampaignAttempt.new(id)
	if not daily.is_empty():
		loaded_attempt.daily = daily.merged({"ruleset": int(daily.ruleset)}, true)
	return run

static func _recover_discoveries(run: GameSession, profile: PlayerProfile, id: String) -> bool:
	var changed := false
	for tower in run.towers:
		var word := tower.definition.entry.word
		changed = profile.discover(word, "tower", id, null) or changed
		var provenance: Dictionary = profile.discoveries[word].tower
		if not run.level.balance.elemental:
			changed = profile.discover(word, "upgrade", provenance.attempt, provenance.at) or changed
		for upgrade in tower.upgrades:
			if upgrade != null:
				changed = profile.discover(upgrade.word, "upgrade", id, null) or changed
	for board_word in run.board_words:
		changed = profile.discover(board_word.text, "board", id, null) or changed
	return changed

# A failed replacement keeps the live attempt and its checkpoint together.
func stage_campaign(profile: PlayerProfile, run: GameSession, attempt: CampaignAttempt,
		replacing: bool) -> bool:
	retry_profile(profile)
	if save_campaign(run, attempt):
		return true
	# An ordinary first run can still play when storage is unavailable.
	return (not replacing or not _records.available()) and not attempt.is_official() and _recovery_unstaged.is_empty()

static func _matches_attempt(run: GameSession, daily: Dictionary) -> bool:
	if run.config == null:
		return daily.is_empty() and run.level.seed_word.is_empty()
	if run.config.mode == "tutorial":
		return daily.is_empty()
	return run.config.mode == CampaignAttempt.mode_for(daily) and (daily.is_empty() or (
		daily.ruleset == GameSession.RULESET and run.config.challenge == DailyChallenge.new(daily.date).seed))

func save_campaign(run: GameSession, attempt: CampaignAttempt = null) -> bool:
	var identity := attempt if attempt != null else CampaignAttempt.new()
	if run.level.balance.spec not in [CampaignBalance.DEFAULT, CampaignBalance.RANDOM_RACKS, CampaignBalance.ELEMENTAL,
			CampaignBalance.DEVELOPMENT, CampaignBalance.TIERS] or not _matches_attempt(run, identity.daily):
		return false
	if not _recovery_unstaged.is_empty():
		campaign_feedback = "Campaign checkpointing is suspended until the completed result can be saved."
		feedback_changed.emit()
		return false
	var snapshot := run.build_snapshot()
	if snapshot.is_empty():
		return false
	var result := _records.write_record("campaign", CAMPAIGN_VERSION, {"attempt": identity.id, "daily": identity.daily,
		"ruleset": {CampaignBalance.DEVELOPMENT: 7, CampaignBalance.TIERS: 8,
			CampaignBalance.ELEMENTAL: 9, CampaignBalance.RANDOM_RACKS: 10}.get(
			run.level.balance.spec, GameSession.RULESET), "build": snapshot})
	campaign_feedback = "" if result == OK else "Progress could not be saved. Check local storage permissions."
	feedback_changed.emit()
	return result == OK

func clear_campaign() -> void:
	var result := _records.clear_record("campaign")
	campaign_feedback = "" if result == OK else "The completed campaign save could not be cleared. Check local storage permissions."
	feedback_changed.emit()


func browser_sync_failed() -> void:
	browser_feedback = "Browser storage could not save recent changes. Check site storage and reload."
	feedback_changed.emit()
