class_name TowerInstance
extends RefCounted

const UPGRADE_SLOTS := 3

var cell: Vector2i
var stack_self_upgrades := true
var terrain: LevelDefinition.Terrain
var definition: TowerDefinition
var upgrades: Array[UpgradeDefinition] = [null, null, null]
var bonuses: Dictionary = {}
var configuration: TowerConfiguration
var effective_configuration: TowerConfiguration
var cooldowns: Array[float] = []
var support_bonuses: Dictionary[String, float] = {}

func _init(board_cell: Vector2i, base: TowerDefinition, tile := LevelDefinition.Terrain.ORDINARY,
		stack := true) -> void:
	cell = board_cell
	definition = base
	terrain = tile
	stack_self_upgrades = stack
	resolve()

func resolve() -> void:
	var previous: Dictionary[GameplayBehavior, float] = {}
	if configuration != null:
		for index in range(configuration.behaviors.size()):
			previous[configuration.behaviors[index].specification] = cooldowns[index]
	configuration = configuration_for(bonuses, upgrades)
	effective_configuration = configuration.with_support(support_bonuses)
	cooldowns.clear()
	for resolved in configuration.behaviors:
		cooldowns.append(previous.get(resolved.specification, 0.0))


func configuration_for(word_bonuses: Dictionary, installed: Array[UpgradeDefinition]) -> TowerConfiguration:
	return TowerConfiguration.resolve(definition, word_bonuses, installed, terrain, stack_self_upgrades)
