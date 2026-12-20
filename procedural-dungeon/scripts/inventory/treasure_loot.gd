class_name TreasureLoot
extends RefCounted
## Deterministic loot catalog and seeded RNG rolls for Treasure Room chests.

const ItemDataScript := preload("res://scripts/inventory/item_data.gd")

const CHEST_RNG_SALT := 5_432_109
const HEALING_POTION_ID := "healing_potion"
const EXPLOSIVE_FLASK_ID := "explosive_flask"
const SPEED_FLASK_ID := "speed_flask"
const Atlas := preload("res://scripts/rendering/dungeon_tileset_atlas.gd")

const EQUIPMENT_LOOT_IDS: Array[String] = [
	"vital_charm",
	"vital_helm",
	"vital_armor",
]


static func register_default_items(item_database: ItemDatabase) -> void:
	if item_database == null:
		return
	for definition in build_default_definitions():
		var lookup: Dictionary = item_database.get_item_definition(definition.id)
		if not lookup.get("ok", false):
			item_database.register_definition(definition)


static func build_default_definitions() -> Array[ItemData]:
	var items: Array[ItemData] = []

	var potion := ItemDataScript.new()
	potion.id = HEALING_POTION_ID
	potion.name = "Healing Potion"
	potion.description = "Restores 35 HP when consumed."
	potion.icon = null
	potion.category = "Consumable"
	potion.item_type = "consumable"
	potion.tags = ["consumable", "potion"]
	potion.allowed_slot_types = []
	potion.slots_required = 0
	potion.effects = [{"type": "heal", "value": 35}]
	potion.stackable = true
	potion.max_stack = 3
	items.append(potion)
	items.append(_make_flask(EXPLOSIVE_FLASK_ID, "Bình nổ",
		"Ném xa 6 ô, gây 30 sát thương trong bán kính 1,5 ô.",
		Atlas.FLASK_BIG_YELLOW, {"type": "explosion", "damage": 30, "range_cells": 6.0, "radius_cells": 1.5}))
	items.append(_make_flask(SPEED_FLASK_ID, "Bình chạy nhanh",
		"Tăng 40% tốc độ di chuyển trong 8 giây.",
		Atlas.FLASK_BIG_BLUE, {"type": "speed_boost", "multiplier": 1.4, "duration_ticks": 480}))

	items.append(_make_max_hp_equipment(
		"vital_charm",
		"Vital Charm",
		"Accessory that grants +15 Max HP.",
		["accessory"],
		15
	))
	items.append(_make_max_hp_equipment(
		"vital_helm",
		"Vital Helm",
		"Helmet that grants +20 Max HP.",
		["helmet"],
		20
	))
	items.append(_make_max_hp_equipment(
		"vital_armor",
		"Vital Armor",
		"Armor that grants +30 Max HP.",
		["armor"],
		30
	))

	return items


static func _make_flask(id: String, display_name: String, description: String, region: Rect2, effect: Dictionary) -> ItemData:
	var item := ItemDataScript.new()
	item.id = id
	item.name = display_name
	item.description = description
	var icon := AtlasTexture.new()
	icon.atlas = Atlas.get_texture()
	icon.region = region
	item.icon = icon
	item.category = "Consumable"
	item.item_type = "consumable"
	item.tags = ["consumable", "potion"]
	item.effects = [effect]
	item.stackable = true
	item.max_stack = 3
	return item


static func _make_max_hp_equipment(
	item_id: String,
	display_name: String,
	description_text: String,
	allowed_slots: Array[String],
	max_hp_bonus: int
) -> ItemData:
	var item := ItemDataScript.new()
	item.id = item_id
	item.name = display_name
	item.description = description_text
	item.icon = null
	item.category = "Equipment"
	item.item_type = "equipment"
	item.tags = ["equipment", "max_hp"]
	item.allowed_slot_types = allowed_slots
	item.slots_required = 1
	item.effects = [{
		"type": "stat",
		"stat": "max_hp",
		"operation": "add",
		"value": max_hp_bonus,
		"hp_behavior": "increase_max_and_current",
	}]
	item.stackable = false
	item.max_stack = 1
	return item


static func chest_rng(
	run_seed: int,
	room_index: int,
	chest_cell: Vector2i
) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	var mixed: int = (
		(run_seed * 1000003)
		^ (room_index * 73856093)
		^ (chest_cell.x * 19349663)
		^ (chest_cell.y * 83492791)
		^ CHEST_RNG_SALT
	)
	rng.seed = mixed
	return rng


static func roll_loot(rng: RandomNumberGenerator) -> Array[Dictionary]:
	var loot: Array[Dictionary] = []
	var equip_index: int = rng.randi_range(0, EQUIPMENT_LOOT_IDS.size() - 1)
	loot.append({
		"item_id": EQUIPMENT_LOOT_IDS[equip_index],
		"amount": 1,
	})
	var potion_count: int = rng.randi_range(1, 2)
	loot.append({
		"item_id": HEALING_POTION_ID,
		"amount": potion_count,
	})
	return loot
