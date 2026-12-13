class_name TowerInstance
extends RefCounted

const UPGRADE_SLOTS := 3
const Values := preload("res://src/snapshot_values.gd")

var cell: Vector2i
var terrain: LevelDefinition.Terrain
var definition: TowerDefinition
var upgrades: Array[UpgradeDefinition] = [null, null, null]
var passives: Dictionary = {}
var bonuses: Dictionary = {}
var configuration: TowerConfiguration
var effective_configuration: TowerConfiguration
var cooldowns: Array[float] = []
var support_bonuses: Dictionary[String, float] = {}

func _init(board_cell: Vector2i, base: TowerDefinition, tile := LevelDefinition.Terrain.ORDINARY) -> void:
	cell = board_cell
	definition = base
	terrain = tile
	resolve()

func resolve() -> void:
	var previous: Array[ResolvedBehavior] = []
	if configuration != null:
		previous = configuration.behaviors
	var remaining := cooldowns.duplicate()
	configuration = configuration_for(bonuses, upgrades)
	effective_configuration = configuration.with_support(support_bonuses)
	cooldowns.clear()
	for resolved in configuration.behaviors:
		var index := resolved.retained_from(previous)
		cooldowns.append(remaining[index] if index >= 0 else 0.0)


func configuration_for(word_bonuses: Dictionary, installed: Array[UpgradeDefinition]) -> TowerConfiguration:
	return TowerConfiguration.resolve(definition, word_bonuses, installed, terrain, passives)

func cooldown_snapshot() -> Dictionary:
	var saved := {}
	for index in configuration.behaviors.size():
		saved[configuration.behaviors[index].semantic_id] = Values.encode_float(cooldowns[index])
	return saved

func restore_cooldowns(saved: Variant, legacy: bool) -> bool:
	if legacy and saved is Array:
		var base_only := not has_upgrades()
		if base_only and saved.size() != cooldowns.size():
			return false
		for index in saved.size():
			var value := Values.decode_float(saved[index])
			if not Values.number(value, 0.0, INF):
				return false
			if base_only:
				cooldowns[index] = value
		return true
	if not saved is Dictionary or saved.size() != cooldowns.size():
		return false
	for index in configuration.behaviors.size():
		var value := Values.decode_float(saved.get(configuration.behaviors[index].semantic_id))
		if not Values.number(value, 0.0, INF):
			return false
		cooldowns[index] = value
	return true


func has_upgrades() -> bool:
	return upgrades.any(func(upgrade: UpgradeDefinition) -> bool: return upgrade != null)
