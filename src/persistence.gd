class_name WordcraftPersistence
extends RefCounted

const Records := preload("res://src/local_records.gd")
const Values := preload("res://src/snapshot_values.gd")
const SETTINGS_VERSION := 1
const CAMPAIGN_VERSION := 1

signal feedback_changed

var settings_feedback := ""
var campaign_feedback := ""
var browser_feedback := ""
var _records: Records

func _init(directory := "user://records") -> void:
	_records = Records.new(directory)

func load_settings(settings: ApplicationSettings) -> void:
	settings_feedback = ""
	var result := _records.read_record("settings", SETTINGS_VERSION)
	if result.has("error"):
		settings_feedback = "Settings storage is %s. Change a setting to save new preferences." % result.error
		return
	var data: Dictionary = result.get("data", {})
	var speed: Variant = data.get("speed", ApplicationSettings.Speed.NORMAL)
	var motion: Variant = data.get("reduced_motion", false)
	if not Values.integer(speed, ApplicationSettings.Speed.NORMAL, ApplicationSettings.Speed.DOUBLE) or not motion is bool:
		settings_feedback = "Saved settings are invalid. Change a setting to save new preferences."
		return
	settings.speed = int(speed) as ApplicationSettings.Speed
	settings.reduced_motion = motion

func save_settings(settings: ApplicationSettings) -> void:
	var result := _records.write_record("settings", SETTINGS_VERSION,
		{"speed": settings.speed, "reduced_motion": settings.reduced_motion})
	settings_feedback = "" if result == OK else "Settings could not be saved. Check local storage permissions."
	feedback_changed.emit()

func load_campaign(corpus: PlayableCorpus) -> GameSession:
	campaign_feedback = ""
	var result := _records.read_record("campaign", CAMPAIGN_VERSION)
	if result.has("error"):
		campaign_feedback = "Campaign save is %s. Start a new run to create a checkpoint." % result.error
		return null
	if not result.has("data"):
		return null
	var run := GameSession.from_build_snapshot(result.data, corpus)
	if run == null:
		campaign_feedback = "Campaign could not be restored. Start a new run to create a checkpoint."
	return run

func save_campaign(run: GameSession) -> void:
	var snapshot := run.build_snapshot()
	if snapshot.is_empty():
		return
	var result := _records.write_record("campaign", CAMPAIGN_VERSION, snapshot)
	campaign_feedback = "" if result == OK else "Progress could not be saved. Check local storage permissions."
	feedback_changed.emit()

func clear_campaign() -> void:
	var result := _records.clear_record("campaign")
	campaign_feedback = "" if result == OK else "The completed campaign save could not be cleared. Check local storage permissions."
	feedback_changed.emit()


func browser_sync_failed() -> void:
	browser_feedback = "Browser storage could not save recent changes. Check site storage and reload."
	feedback_changed.emit()
