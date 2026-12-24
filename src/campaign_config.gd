class_name CampaignConfig
extends RefCounted

const Passives := preload("res://src/passives.gd")
const Tutorial := preload("res://src/tutorial_campaign.gd")
const STANDARD := "Shorthand"
const MODES := ["campaign", "official", "practice", "developer", "tutorial"]

var challenge: String:
	get: return _challenge
var opening: String:
	get: return _opening
var passive: String:
	get: return _passive
var balance: CampaignBalance:
	get: return _balance
var mode: String:
	get: return _mode

var _library: Dictionary = {}

var _challenge: String
var _opening: String
var _passive: String
var _balance: CampaignBalance
var _mode: String

func library_snapshot() -> Dictionary:
	return _library.duplicate()

func has_upgrade(id: String) -> bool:
	return id in _library.values()

static func create(corpus: PlayableCorpus, word: String, letters: String, id: String,
		rules: CampaignBalance, kind: String, progress: Progression = null,
		library: Dictionary = {}) -> CampaignConfig:
	if kind == "campaign" and (rules == null or rules.spec != CampaignBalance.DEFAULT or progress == null or word.length() > progress.limit \
			or letters not in progress.openings(word) or id not in progress.unlocked):
		return null
	return restore(corpus, word, letters, id, rules, kind, library)

# A checkpoint freezes eligibility even if the profile has since changed.
static func restore(corpus: PlayableCorpus, word: String, letters: String, id: String,
		rules: CampaignBalance, kind: String, library: Variant = {}) -> CampaignConfig:
	if not LibraryUpgrades.valid(library) or (kind != "campaign" and not library.is_empty()):
		return null
	if rules == null or kind not in MODES or word.is_empty() or corpus.seed_word(word) != word \
			or letters.length() != word.length() or corpus.seed_word(letters) != letters:
		return null
	if (kind != "developer" and rules.spec != CampaignBalance.DEFAULT) or not Passives.BUFFS.has(id):
		return null
	if kind == "tutorial" and word != Tutorial.SEED:
		return null
	if kind in ["official", "practice", "tutorial"] and (letters != word or id != STANDARD):
		return null
	var config := _make(word, letters, id, rules, kind)
	config._library = library.duplicate()
	return config

static func from_snapshot(corpus: PlayableCorpus, level: LevelDefinition, data: Dictionary) -> CampaignConfig:
	var id: Variant = data.get("buff")
	if not id is String:
		return null
	var rules := level.balance
	var word := level.seed_word
	if not data.get("mode") is String or not data.get("opening") is String:
		return null
	if data.mode == "developer" and word.is_empty() and data.opening == level.opening_letters:
		return authored(level, id) if data.get("library", {}) == {} else null
	return restore(corpus, word, data.opening, id, rules, data.mode, data.get("library", {}))

static func authored(level: LevelDefinition, id: String) -> CampaignConfig:
	if not level.seed_word.is_empty() or not Passives.BUFFS.has(id):
		return null
	return _make("", level.opening_letters, id, level.balance, "developer")

static func _make(word: String, letters: String, id: String, rules: CampaignBalance, kind: String) -> CampaignConfig:
	var config := CampaignConfig.new()
	config._challenge = word
	config._opening = letters
	config._passive = id
	config._balance = rules
	config._mode = kind
	return config
