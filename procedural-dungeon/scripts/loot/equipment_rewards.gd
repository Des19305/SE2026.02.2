extends RefCounted
## Helmets and armour that cleared combat rooms can drop (Issue #69, group 2).
##
## The items are ordinary Equipment definitions: once picked up they sit in the
## Inventory and are equipped through EquipmentManager like any other item.
## Their only stat today is +Max HP, the one stat Player and EquipmentManager
## support. IDs are distinct from the treasure-chest items of PR #64
## (vital_helm, vital_armor, ...), so both can be registered together.

const ItemDataScript := preload("res://scripts/inventory/item_data.gd")

## Drop table, rarest last. weight is relative within this list.
const ITEMS: Array[Dictionary] = [
	{"id": "leather_cap", "name": "Leather Cap", "slot": "helmet", "max_hp": 10, "weight": 4},
	{"id": "leather_vest", "name": "Leather Vest", "slot": "armor", "max_hp": 15, "weight": 4},
	{"id": "iron_helm", "name": "Iron Helm", "slot": "helmet", "max_hp": 20, "weight": 2},
	{"id": "chain_mail", "name": "Chain Mail", "slot": "armor", "max_hp": 30, "weight": 1},
]


static func is_reward_item(item_id: String) -> bool:
	return find(item_id) != {}


static func find(item_id: String) -> Dictionary:
	for item in ITEMS:
		if item["id"] == item_id:
			return item
	return {}


## Picks one item ID from ITEMS by weight with [param rng].
static func roll_item(rng: RandomNumberGenerator) -> String:
	var total := 0
	for item in ITEMS:
		total += int(item["weight"])
	var pick := rng.randi_range(0, total - 1)
	for item in ITEMS:
		pick -= int(item["weight"])
		if pick < 0:
			return item["id"]
	return ITEMS[0]["id"]


static func build_definition(item: Dictionary) -> ItemData:
	var definition: ItemData = ItemDataScript.new()
	definition.id = item["id"]
	definition.name = item["name"]
	definition.description = "+%d Max HP. Dropped after clearing a room." % item["max_hp"]
	definition.icon = null
	definition.category = "Equipment"
	definition.item_type = "equipment"
	definition.tags = ["room_reward"]
	definition.allowed_slot_types = [String(item["slot"])]
	definition.slots_required = 1
	definition.effects = [{
		"type": "stat",
		"stat": "max_hp",
		"operation": "add",
		"value": int(item["max_hp"]),
		"hp_behavior": "increase_max_and_current",
	}]
	definition.stackable = false
	definition.max_stack = 1
	return definition


## Registers every reward item that is not registered yet. Returns the number
## registered by this call.
static func register_all(item_database: ItemDatabase) -> int:
	var added := 0
	for item in ITEMS:
		if bool(item_database.get_item_definition(item["id"]).get("ok", false)):
			continue
		if bool(item_database.register_definition(build_definition(item)).get("ok", false)):
			added += 1
	return added
