class_name ItemData
extends Resource

@export var id: String
@export var name: String
@export var description: String
@export var icon: Texture2D
@export var category: String
@export var item_type: String
@export var tags: Array[String]
@export var allowed_slot_types: Array[String]
@export var slots_required: int
@export var effects: Array
@export var stats: Dictionary = {}
@export var stackable: bool
@export var max_stack: int
