class_name TreasureChest
extends Node2D
## Interactive Treasure Room chest: renders closed vs. open sprite (with headless
## fallback) and holds persistent seeded loot_items that transfer atomically
## into InventoryManager.
##
## A chest spawned by Main holds 3 TreasureChoice offers: the player picks one
## with choose_offer() and the other two disappear. A chest whose loot_items
## are plain {"item_id", "amount"} entries keeps the old take/take-all rules.

const Atlas := preload("res://scripts/rendering/dungeon_tileset_atlas.gd")
const TreasureLootScript := preload("res://scripts/inventory/treasure_loot.gd")
const TreasureChoiceScript := preload("res://scripts/loot/treasure_choice.gd")

const FALLBACK_CLOSED_COLOR := Color("#ebcb8b")
const FALLBACK_OPEN_COLOR := Color("#7c6f55")
const FALLBACK_OPEN_INNER_COLOR := Color("#2e3440")

signal opened(chest: TreasureChest, initial_items: Array)
signal offer_chosen(chest: TreasureChest, offer_id: String)

var room_index: int = -1
var cell: Vector2i = Vector2i.ZERO
var loot_items: Array[Dictionary] = []
## The chest gives one upgrade core. Main rolls the cards when it is opened,
## because they depend on the cores the player owns by then.
var holds_core := false
var _opened: bool = false
var _chosen_offer_id: String = ""
var _tileset_override: Texture2D = null


static func get_chest_cell_for_room(rect: Rect2i, grid: DungeonGrid = null) -> Vector2i:
	var center := rect.position + rect.size / 2
	var preferred := center + Vector2i(0, -2)
	if rect.has_point(preferred) and (grid == null or grid.is_walkable(preferred)):
		return preferred
	if rect.has_point(center) and (grid == null or grid.is_walkable(center)):
		return center

	var best_cell := Vector2i(-1, -1)
	var best_manhattan := 2147483647
	var best_chebyshev := 2147483647
	for y in range(rect.position.y, rect.end.y):
		for x in range(rect.position.x, rect.end.x):
			var candidate := Vector2i(x, y)
			if grid != null and not grid.is_walkable(candidate):
				continue
			var dx := absi(candidate.x - center.x)
			var dy := absi(candidate.y - center.y)
			var manhattan := dx + dy
			var chebyshev := maxi(dx, dy)
			if (
				manhattan < best_manhattan
				or (manhattan == best_manhattan and chebyshev < best_chebyshev)
			):
				best_manhattan = manhattan
				best_chebyshev = chebyshev
				best_cell = candidate
	return best_cell


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST


func setup(
	p_room_index: int,
	p_cell: Vector2i,
	run_seed: int,
	tileset: Texture2D = null,
	include_combat_boons: bool = true,
	excluded_offers: Array = []
) -> void:
	room_index = p_room_index
	cell = p_cell
	_opened = false
	holds_core = false
	_chosen_offer_id = ""
	_tileset_override = tileset
	position = Vector2(cell * DungeonGrid.CELL_SIZE) + Vector2.ONE * (DungeonGrid.CELL_SIZE * 0.5)
	var rng := TreasureLootScript.chest_rng(run_seed, room_index, cell)
	loot_items = TreasureChoiceScript.roll_offers(rng, include_combat_boons, excluded_offers)
	queue_redraw()


## Replaces the rolled offers with one upgrade core.
func hold_core() -> void:
	holds_core = true
	loot_items.clear()


func take_core(core_id: String) -> void:
	_chosen_offer_id = core_id


## True while the chest holds "choose 1 of 3" offers (or after one was taken).
func is_choice_chest() -> bool:
	if not _chosen_offer_id.is_empty():
		return true
	for entry in loot_items:
		if TreasureChoiceScript.is_offer_entry(entry):
			return true
	return false


## offer_id the player took, or "" before a choice.
func get_chosen_offer_id() -> String:
	return _chosen_offer_id


## Takes offer [param index] and discards the rest. [param context] is passed
## to TreasureChoice.apply_offer (inventory_manager, player, reward_manager).
## On failure (bag full, HP already full, ...) every offer stays.
func choose_offer(index: int, context: Dictionary) -> Dictionary:
	if not _chosen_offer_id.is_empty():
		return {"ok": false, "error": "already_chosen", "offer_id": _chosen_offer_id}
	if index < 0 or index >= loot_items.size():
		return {"ok": false, "error": "invalid_index", "offer_id": ""}
	var offer_id: String = str(loot_items[index].get("offer_id", ""))
	if not TreasureChoiceScript.has_offer(offer_id):
		return {"ok": false, "error": "not_an_offer", "offer_id": offer_id}
	var res: Dictionary = TreasureChoiceScript.apply_offer(offer_id, context)
	if not bool(res.get("ok", false)):
		return res
	_chosen_offer_id = offer_id
	loot_items.clear()
	offer_chosen.emit(self, offer_id)
	return res


func is_opened() -> bool:
	return _opened


func is_empty() -> bool:
	return loot_items.is_empty()


func get_sprite_state() -> String:
	return "open" if _opened else "closed"


func get_sprite_frame_name() -> String:
	return "chest_full_open_anim_f2.png" if _opened else "chest_full_open_anim_f0.png"


func get_atlas_region() -> Rect2:
	return Atlas.CHEST_OPEN if _opened else Atlas.CHEST_CLOSED


func get_loot_items() -> Array[Dictionary]:
	return loot_items.duplicate(true)


func get_planned_loot() -> Array[Dictionary]:
	return loot_items.duplicate(true)


func can_interact(player_cell: Vector2i) -> bool:
	var dx: int = absi(player_cell.x - cell.x)
	var dy: int = absi(player_cell.y - cell.y)
	return maxi(dx, dy) <= 1


func open_chest(player_cell: Vector2i) -> Dictionary:
	if not can_interact(player_cell):
		return {"ok": false, "error": "out_of_range", "items": []}
	if not _opened:
		_opened = true
		queue_redraw()
		opened.emit(self, get_loot_items())
	return {
		"ok": true,
		"error": "",
		"items": get_loot_items(),
		"empty": loot_items.is_empty(),
	}


func take_item(index: int, inventory_manager: InventoryManager) -> Dictionary:
	if inventory_manager == null:
		return {"ok": false, "error": "missing_inventory", "item_id": "", "added": 0, "remainder": 0}
	if index < 0 or index >= loot_items.size():
		return {"ok": false, "error": "invalid_index", "item_id": "", "added": 0, "remainder": 0}
	if is_choice_chest():
		return {"ok": false, "error": "choose_one", "item_id": "", "added": 0, "remainder": 0}

	var entry: Dictionary = loot_items[index]
	var item_id: String = str(entry.get("item_id", ""))
	var amount: int = int(entry.get("amount", 0))
	if item_id.is_empty() or amount <= 0:
		loot_items.remove_at(index)
		return {"ok": false, "error": "invalid_item", "item_id": item_id, "added": 0, "remainder": 0}

	var transfer: Dictionary = inventory_manager.add_item_with_remainder(item_id, amount)
	var added: int = int(transfer.get("added", 0))
	var remainder: int = int(transfer.get("remainder", amount))
	if added <= 0:
		return {
			"ok": false,
			"partial": false,
			"error": str(transfer.get("error", "inventory_full")),
			"item_id": item_id,
			"added": 0,
			"remainder": amount,
		}

	if remainder > 0:
		loot_items[index]["amount"] = remainder
		return {
			"ok": true,
			"partial": true,
			"error": "inventory_full",
			"item_id": item_id,
			"added": added,
			"remainder": remainder,
		}

	loot_items.remove_at(index)
	return {
		"ok": true,
		"partial": false,
		"error": "",
		"item_id": item_id,
		"added": added,
		"remainder": 0,
	}


func take_all(inventory_manager: InventoryManager) -> Dictionary:
	if inventory_manager == null:
		return {"ok": false, "error": "missing_inventory", "taken": [], "inventory_full": false, "remaining": get_loot_items()}
	if is_choice_chest():
		return {"ok": false, "error": "choose_one", "taken": [], "inventory_full": false, "remaining": get_loot_items()}

	var taken: Array[Dictionary] = []
	var had_full_failure := false
	var idx := 0
	while idx < loot_items.size():
		var res: Dictionary = take_item(idx, inventory_manager)
		var added: int = int(res.get("added", 0))
		if added > 0:
			taken.append({
				"item_id": str(res.get("item_id", "")),
				"amount": added,
			})
		if int(res.get("remainder", 0)) > 0 or not bool(res.get("ok", false)):
			had_full_failure = true
			idx += 1

	return {
		"ok": not taken.is_empty(),
		"error": "inventory_full" if taken.is_empty() and had_full_failure else "",
		"taken": taken,
		"inventory_full": had_full_failure,
		"remaining": get_loot_items(),
	}


func _draw() -> void:
	var sheet: Texture2D = _tileset_override
	if sheet == null and get_parent() != null and "tileset" in get_parent():
		sheet = get_parent().get("tileset") as Texture2D
	if sheet == null:
		sheet = Atlas.get_texture()

	var tile_size := float(DungeonGrid.CELL_SIZE)
	var cell_rect := Rect2(Vector2.ONE * (-tile_size * 0.5), Vector2.ONE * tile_size)
	if sheet != null:
		draw_texture_rect_region(sheet, cell_rect, get_atlas_region())
		return

	var prop_rect := cell_rect.grow(-8.0)
	if _opened:
		draw_rect(prop_rect, FALLBACK_OPEN_COLOR)
		draw_rect(prop_rect.grow(-4.0), FALLBACK_OPEN_INNER_COLOR)
	else:
		draw_rect(prop_rect, FALLBACK_CLOSED_COLOR)
