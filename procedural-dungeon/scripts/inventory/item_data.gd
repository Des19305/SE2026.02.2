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


## Shared validation for inventory use and hotbar assignment.
func consumable_effect() -> Dictionary:
	var invalid := {"ok": false, "error": "item_not_usable", "effect": {}}
	if item_type != "consumable" or effects.size() != 1 or not effects[0] is Dictionary:
		return invalid
	var effect: Dictionary = effects[0]
	var keys: Array = []
	match effect.get("type"):
		"heal": keys = ["value"]
		"speed_boost": keys = ["multiplier", "duration_ticks"]
		"explosion": keys = ["damage", "range_cells", "radius_cells"]
		_: return invalid
	for key in effect:
		if key != "type" and not keys.has(key):
			return invalid
	for key in keys:
		var value: Variant = effect.get(key)
		if not (value is int or value is float) or not is_finite(float(value)) or value <= 0:
			return {"ok": false, "error": "effect_failed", "effect": {}}
		if key in ["value", "duration_ticks", "damage"] and not value is int:
			return {"ok": false, "error": "effect_failed", "effect": {}}
	if effect["type"] == "speed_boost" and effect["multiplier"] <= 1.0:
		return {"ok": false, "error": "effect_failed", "effect": {}}
	return {"ok": true, "error": "", "effect": effect.duplicate(true)}
