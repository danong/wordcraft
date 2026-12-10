class_name TowerInstance
extends RefCounted

const UPGRADE_SLOTS := 3

var cell: Vector2i
var definition: TowerDefinition
var upgrades: Array[UpgradeDefinition] = [null, null, null]
var bonuses: Dictionary = {}
var configuration: TowerConfiguration
var cooldowns: Array[float] = []

func _init(board_cell: Vector2i, base: TowerDefinition) -> void:
	cell = board_cell
	definition = base
	resolve()
	cooldowns.resize(configuration.behaviors.size())
	cooldowns.fill(0.0)

func resolve() -> void:
	configuration = TowerConfiguration.resolve(definition, bonuses, upgrades)
