class_name ShopMerchant
extends Node2D
## A floor-local merchant. Stock stays on the model while the UI is closed.

const Atlas := preload("res://scripts/rendering/dungeon_tileset_atlas.gd")
const MERCHANT_REGION := Rect2(128, 292, 16, 28) # dwarf_m_idle_anim_f0

var room_index := -1
var cell := Vector2i(-1, -1)
var goods: Array[Dictionary] = []


static func merchant_cell(rect: Rect2i, grid: DungeonGrid) -> Vector2i:
	var preferred := TreasureChest.get_chest_cell_for_room(rect, grid)
	# In small legacy rectangles the chest position can be on an entrance edge.
	if rect.grow(-1).has_point(preferred):
		return preferred
	var center := rect.get_center()
	return center if grid.is_walkable(center) else Vector2i(-1, -1)


func setup(index: int, at: Vector2i, floor_seed: int, floor_number: int = 1, excluded_offers: Array = []) -> void:
	room_index = index
	cell = at
	position = Vector2(cell * DungeonGrid.CELL_SIZE) + Vector2.ONE * (DungeonGrid.CELL_SIZE * 0.5)
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	goods = ShopCatalog.roll(floor_seed, room_index, floor_number, excluded_offers)
	queue_redraw()


func can_interact(player_cell: Vector2i) -> bool:
	var diff := (player_cell - cell).abs()
	return maxi(diff.x, diff.y) == 1


func buy(index: int, player: Node, inventory: InventoryManager, rewards: Node) -> Dictionary:
	if not is_instance_valid(player) or not player.is_alive() or not can_interact(player.cell):
		return {"ok": false, "error": "out_of_range"}
	if index < 0 or index >= goods.size():
		return {"ok": false, "error": "invalid_index"}
	var entry := goods[index]
	if entry["stock"] <= 0:
		return {"ok": false, "error": "sold_out"}
	var core_id := UpgradeCores.core_for_offer(entry["id"]) if entry.get("offer", false) else ""
	var uses_core: bool = player is Player and player.cores_enabled and not core_id.is_empty()
	if uses_core and not player.can_gain_core(core_id):
		return {"ok": false, "error": "boon_full"}
	var price: int = entry["price"]
	if rewards == null or rewards.coins < price:
		return {"ok": false, "error": "not_enough_coins"}
	var result := {"ok": false, "error": "busy"}
	# Payment and stock change together, after the all-or-nothing grant succeeds.
	rewards.spend_coins(price, func() -> bool:
		if entry.get("offer", false):
			var offer := TreasureChoice.get_offer(entry["id"])
			if not uses_core and not player.can_gain_run_boon(offer.get("boon", ""), float(offer.get("value", 0))):
				result["error"] = "boon_full"
				return false
			result.merge(TreasureChoice.apply_offer(entry["id"], {"player": player, "inventory_manager": inventory}), true)
		else:
			var added := inventory != null and inventory.add_item(entry["id"], 1)
			result.merge({"ok": added, "error": "" if added else "inventory_full", "items_collected": 1 if added else 0}, true)
		if result["ok"]:
			entry["stock"] -= 1
		return result["ok"]
	)
	return result


func _draw() -> void:
	var sheet := Atlas.get_texture()
	# A small rug and displayed wares share the merchant's visual footprint.
	draw_rect(Rect2(-34, -14, 68, 36), Color("#47383c"))
	draw_rect(Rect2(-32, -12, 64, 32), Color("#735153"))
	draw_rect(Rect2(-30, -10, 60, 28), Color("#523d40"))
	if sheet == null:
		draw_rect(Rect2(-10, -28, 20, 40), Color("#c2a16c"))
		return
	draw_texture_rect_region(sheet, Rect2(-10, -26, 20, 35), MERCHANT_REGION)
	for x in [-30, 12]:
		draw_rect(Rect2(x, 3, 18, 12), Color("#38282b"))
		draw_rect(Rect2(x + 1, 2, 16, 8), Color("#99663f"))
	draw_texture_rect_region(sheet, Rect2(-30, -8, 18, 18), Atlas.FLASK_BIG_RED)
	draw_texture_rect_region(sheet, Rect2(12, -8, 18, 18), Atlas.FLASK_BIG_BLUE)
