class_name TowerDefinition
extends RefCounted

const ElementRules := preload("res://src/elemental_rules.gd")
var entry: LexicalEntry
var behaviors: Array[GameplayBehavior] = []
var upgrade: UpgradeDefinition
var elemental_rules: ElementRules
