class_name TowerDefinition
extends RefCounted

const ElementRules := preload("res://src/elemental_rules.gd")
var word: String
var score: int
var behaviors: Array[GameplayBehavior] = []
var elemental_rules: ElementRules
