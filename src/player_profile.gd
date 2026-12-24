class_name PlayerProfile
extends RefCounted

const Values := preload("res://src/snapshot_values.gd")
const Rules := preload("res://src/word_rules.gd")
const ROLES := {"tower": "Tower", "upgrade": "Upgrade", "board": "Board word"}
const LIMIT := 2147483647

var reactions := {}
var placements: Dictionary = {}
var secrets: Dictionary = {}
var discoveries: Dictionary = {}
var campaigns: Dictionary = {}
var openings := {}
var passive := ""
var tutorial_choice := ""
var tutorial_menu := 0
var library: Dictionary = {}
# One official registration per UTC date. Results live in campaigns.
var official: Dictionary = {}

func official_id(date: String) -> String:
	if official.has(date):
		return official[date].id
	# Completion recovery can outlive the profile file.
	for id: String in campaigns:
		var daily: Dictionary = campaigns[id].get("daily", {})
		if daily.get("official", false) and daily.date == date:
			return id
	return ""

static func valid_id(id: Variant) -> bool:
	return id is String and id.length() == 64 and id.is_valid_hex_number(false) and id == id.to_lower()

static func now() -> int:
	return int(Time.get_unix_time_from_system())

func discover(word: String, role: String, attempt: String, timestamp: Variant) -> bool:
	if not discoveries.has(word):
		discoveries[word] = {}
	if discoveries[word].has(role):
		return false
	discoveries[word][role] = {"at": timestamp, "attempt": attempt}
	return true

func counts() -> Dictionary:
	var result := {"tower": 0, "upgrade": 0, "board": 0}
	for word: String in discoveries:
		for role: String in discoveries[word]:
			result[role] += 1
	return result

func discovered_in(attempt: String) -> PackedStringArray:
	var lines := PackedStringArray()
	for word: String in discoveries:
		var roles := PackedStringArray()
		for role: String in ROLES:
			if discoveries[word].has(role) and discoveries[word][role].attempt == attempt:
				roles.append(ROLES[role])
		if not roles.is_empty():
			lines.append("%s  ·  %s" % [word, ", ".join(roles)])
	for key: String in reactions:
		if reactions[key].attempt == attempt:
			lines.append(key.capitalize() + "  ·  Reaction")
	lines.sort()
	return lines

func recent() -> Array[Dictionary]:
	var records: Array[Dictionary] = []
	for id: String in campaigns:
		records.append(campaigns[id].merged({"id": id}))
	records.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return a.id < b.id if a.at == b.at else a.at > b.at)
	return records

func statistics() -> Dictionary:
	var result := {"completed": campaigns.size(), "wins": 0, "defeats": 0, "win_rate": 0.0,
		"best": {}, "longest": {}}
	for record: Dictionary in recent():
		if record.result == "won":
			result.wins += 1
			if result.best.is_empty() or record.score > result.best.score:
				result.best = record
			if result.longest.is_empty() or record.length > result.longest.length:
				result.longest = record
	result.defeats = result.completed - result.wins
	if result.completed > 0:
		result.win_rate = float(result.wins) / result.completed
	return result

static func valid_result(record: Variant) -> bool:
	if not record is Dictionary or not CampaignAttempt.valid_daily(record.get("daily", {})) \
		or not Values.letters(record.get("seed"), 10):
		return false
	if not Values.integer(record.get("score"), 0, 100) or record.score != Rules.score(record.seed):
		return false
	if not Values.integer(record.get("length"), 1, LIMIT) or not Values.integer(record.get("initial"), 1, LIMIT):
		return false
	if not Values.integer(record.get("core"), 0, int(record.initial)) or not Values.integer(record.get("cleared"), 0, int(record.length)):
		return false
	if not Values.integer(record.get("towers"), 0, LIMIT):
		return false
	if not Values.integer(record.get("at"), 0, 253402300799):
		return false
	return (record.get("result") == "won" and record.core > 0 and record.cleared == record.length) \
		or (record.get("result") == "lost" and record.core == 0 and record.cleared < record.length)

func restore(data: Dictionary) -> bool:
	if not data.get("words") is Dictionary or not data.get("campaigns") is Dictionary:
		return false
	for word: Variant in data.words:
		if not Values.letters(word, 1024) or word.length() < 3:
			return false
		var roles: Variant = data.words[word]
		if not roles is Dictionary or roles.is_empty():
			return false
		for role: Variant in roles:
			var discovery: Variant = roles[role]
			if not ROLES.has(role) or not discovery is Dictionary or not valid_id(discovery.get("attempt")) \
					or not discovery.has("at") or (discovery.at != null and not Values.integer(discovery.at, 0, 253402300799)):
				return false
	for id: Variant in data.campaigns:
		if not valid_id(id) or not valid_result(data.campaigns[id]):
			return false
	var participation: Variant = data.get("official")
	if not participation is Dictionary:
		return false
	for date: Variant in participation:
		var entry: Variant = participation[date]
		if not DailyChallenge.valid_date(date) or not entry is Dictionary or not valid_id(entry.get("id")) \
			or not Values.integer(entry.get("ruleset"), 1, LIMIT):
			return false
	openings.clear()
	var saved: Variant = data.get("openings")
	if saved is Dictionary:
		for key: Variant in saved:
			if saved[key] is String and str(saved[key].length()) == key:
				openings[key] = saved[key]
	passive = data.passive if data.get("passive") is String else ""
	for key in ["placements", "secrets"]:
		if not data.get(key) is Dictionary:
			return false
	for key: Variant in data.get("placements"):
		if key not in ["aura", "blast", "projectile", "beam"] \
				or not Values.integer(data.placements[key], 0, 9007199254740991):
			return false
	placements = data.get("placements")
	secrets = data.get("secrets")
	var records: Variant = data.get("reactions")
	if not records is Dictionary:
		return false
	for key: Variant in records:
		var record: Variant = records[key]
		if not key is String or not record is Dictionary or not valid_id(record.get("attempt")):
			return false
		if not record.has("at") or (record.at != null and not Values.integer(record.at, 0, 253402300799)):
			return false
	var choice: Variant = data.get("tutorial_choice")
	var menu: Variant = data.get("tutorial_menu")
	if choice not in ["", "skip", "play"] or not Values.integer(menu, 0, 4):
		return false
	var choices: Variant = data.get("library", {})
	if not LibraryUpgrades.valid(choices):
		return false
	library = choices.duplicate()
	tutorial_choice = choice
	tutorial_menu = int(menu)
	reactions = records
	discoveries = data.words
	campaigns = data.campaigns
	official = participation
	return true

func snapshot() -> Dictionary:
	return {"library": library.duplicate(), "tutorial_choice": tutorial_choice, "tutorial_menu": tutorial_menu,
		"reactions": reactions, "placements": placements, "secrets": secrets,
		"openings": openings, "passive": passive, "words": discoveries, "campaigns": campaigns, "official": official}
