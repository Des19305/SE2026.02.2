class_name TreasureChest
extends Node2D
## Interactive Treasure Room chest: renders closed vs. open sprite (with headless
## fallback) and grants seeded deterministic loot into InventoryManager once.

const DungeonTilesetSpritesScript := preload("res://scripts/visuals/dungeon_tileset_sprites.gd")
const TreasureLootScript := preload("res://scripts/inventory/treasure_loot.gd")

const CHEST_CLOSED_SHEET_CELL := Vector2i(0, 17)
const CHEST_OPEN_SHEET_CELL := Vector2i(1, 17)
const FALLBACK_CLOSED_COLOR := Color("#ebcb8b")
const FALLBACK_OPEN_COLOR := Color("#7c6f55")
const FALLBACK_OPEN_INNER_COLOR := Color("#2e3440")

signal opened(chest: TreasureChest, granted_items: Array)

var room_index: int = -1
var cell: Vector2i = Vector2i.ZERO
var _opened: bool = false
var _loot: Array[Dictionary] = []
var _tileset_override: Texture2D = null


static func get_chest_cell_for_room(rect: Rect2i, grid: DungeonGrid = null) -> Vector2i:
	var center := rect.position + rect.size / 2
	var preferred := center + Vector2i(0, -2)
	if rect.has_point(preferred) and (grid == null or grid.is_walkable(preferred)):
		return preferred
	if grid == null or grid.is_walkable(center):
		return center
	return preferred


func _ready() -> void:
	DungeonTilesetSpritesScript.apply_nearest_filter(self)


func setup(
	p_room_index: int,
	p_cell: Vector2i,
	run_seed: int,
	tileset: Texture2D = null
) -> void:
	room_index = p_room_index
	cell = p_cell
	_opened = false
	_tileset_override = tileset
	position = Vector2(cell * DungeonGrid.CELL_SIZE) + Vector2.ONE * (DungeonGrid.CELL_SIZE * 0.5)
	var rng := TreasureLootScript.chest_rng(run_seed, room_index, cell)
	_loot = TreasureLootScript.roll_loot(rng)
	queue_redraw()


func is_opened() -> bool:
	return _opened


func get_sprite_state() -> String:
	return "open" if _opened else "closed"


func get_sprite_frame_name() -> String:
	return DungeonTilesetSpritesScript.get_chest_frame_name(_opened)


func get_sheet_cell() -> Vector2i:
	return CHEST_OPEN_SHEET_CELL if _opened else CHEST_CLOSED_SHEET_CELL


func get_planned_loot() -> Array[Dictionary]:
	return _loot.duplicate(true)


func can_interact(player_cell: Vector2i) -> bool:
	if _opened:
		return false
	var dx: int = absi(player_cell.x - cell.x)
	var dy: int = absi(player_cell.y - cell.y)
	return maxi(dx, dy) <= 1


func try_open(
	player_cell: Vector2i,
	inventory_manager: InventoryManager
) -> Dictionary:
	if _opened:
		return {"ok": false, "error": "already_opened", "items": []}
	if not can_interact(player_cell):
		return {"ok": false, "error": "out_of_range", "items": []}
	if inventory_manager == null:
		return {"ok": false, "error": "missing_inventory", "items": []}

	var additions: Dictionary = {}
	for entry in _loot:
		var item_id: String = str(entry.get("item_id", ""))
		var amount: int = int(entry.get("amount", 0))
		if item_id.is_empty() or amount <= 0:
			continue
		additions[item_id] = int(additions.get(item_id, 0)) + amount

	var preflight: Dictionary = inventory_manager.preflight_transfer_batch({}, additions)
	if not bool(preflight.get("ok", false)):
		return {
			"ok": false,
			"error": str(preflight.get("error", "inventory_full")),
			"items": [],
		}

	var granted: Array[Dictionary] = []
	for entry in _loot:
		var item_id: String = str(entry.get("item_id", ""))
		var amount: int = int(entry.get("amount", 0))
		if item_id.is_empty() or amount <= 0:
			continue
		if not inventory_manager.add_item(item_id, amount):
			return {"ok": false, "error": "inventory_add_failed", "items": granted}
		granted.append({"item_id": item_id, "amount": amount})

	_opened = true
	queue_redraw()
	opened.emit(self, granted.duplicate(true))
	return {"ok": true, "error": "", "items": granted}


func _draw() -> void:
	var frame_tex := DungeonTilesetSpritesScript.get_chest_texture(_opened)
	if frame_tex != null:
		var draw_size: Vector2 = frame_tex.get_size() * DungeonTilesetSpritesScript.PIXEL_SCALE
		draw_texture_rect(frame_tex, Rect2(-draw_size * 0.5, draw_size), false)
		return

	var sheet: Texture2D = _tileset_override
	if sheet == null and get_parent() != null and "tileset" in get_parent():
		sheet = get_parent().get("tileset") as Texture2D

	var tile_size := float(DungeonGrid.CELL_SIZE)
	var cell_rect := Rect2(Vector2.ONE * (-tile_size * 0.5), Vector2.ONE * tile_size)
	if sheet != null:
		var src := Rect2(Vector2(get_sheet_cell() * int(tile_size)), Vector2.ONE * tile_size)
		draw_texture_rect_region(sheet, cell_rect, src)
		return

	var prop_rect := cell_rect.grow(-8.0)
	if _opened:
		draw_rect(prop_rect, FALLBACK_OPEN_COLOR)
		draw_rect(prop_rect.grow(-4.0), FALLBACK_OPEN_INNER_COLOR)
	else:
		draw_rect(prop_rect, FALLBACK_CLOSED_COLOR)
