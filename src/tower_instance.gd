class_name TowerInstance
extends RefCounted

const UPGRADE_SLOTS := 3

var cell: Vector2i
var definition: TowerDefinition
var upgrades: Array[UpgradeDefinition] = [null, null, null]
var bonuses: Dictionary = {}
var configuration: TowerConfiguration
var effective_configuration: TowerConfiguration
var cooldowns: Array[float] = []
var support_bonuses: Dictionary[String, float] = {}

func _init(board_cell: Vector2i, base: TowerDefinition) -> void:
	cell = board_cell
	definition = base
	resolve()

func resolve() -> void:
	var previous: Dictionary[GameplayBehavior, float] = {}
	if configuration != null:
		for index in range(configuration.behaviors.size()):
			previous[configuration.behaviors[index].specification] = cooldowns[index]
	configuration = TowerConfiguration.resolve(definition, bonuses, upgrades)
	effective_configuration = configuration.with_support(support_bonuses)
	cooldowns.clear()
	for resolved in configuration.behaviors:
		cooldowns.append(previous.get(resolved.specification, 0.0))
