extends Node2D
## Manages floor rewards from cleared rooms, defeated enemies and broken crates.
##
## Add it as a child of the DungeonRenderer (same local space as the Player).
## Everything happens inside the fixed tick: a room is cleared when its last
## enemy dies in Enemy.step_tick, and pickups happen on Player.moved, so the
## same seed and the same inputs give the same coins and HP in a replay.
##
## Only combat rooms that locked their doors give room-clear rewards.

const RoomReward := preload("res://scripts/loot/room_reward.gd")
const Atlas := preload("res://scripts/rendering/dungeon_tileset_atlas.gd")
const RoomTypes := preload("res://scripts/rooms/room_types.gd")

signal rewards_dropped(room_index: int, drops: Array)
## kind is RoomReward.Kind; amount is coins, HP healed or item count.
signal pickup_collected(kind: int, amount: int)
signal potion_pickup_blocked()
signal potion_collected(item_id: String)
signal coins_changed(coins: int)
signal coins_earned(amount: int)
## A helmet or armour piece went into the Inventory.
signal equipment_collected(item_id: String)

const EquipmentRewards := preload("res://scripts/loot/equipment_rewards.gd")

var coins: int = 0
## Where item pickups go. Without it, items stay on the floor.
var inventory_manager: InventoryManager = null
var is_cell_visible: Callable

var _run_seed := 0
var _shop_rooms := false
## Coins only buy levels in this run (no merchants), so drops pay more.
var _level_run := false
var _equipment := true
var _spending_coins := false
var _coin_rooms: Array[int] = []
var _coin_flights: Array[Node2D] = []
var _potion_bob_phase := 0.0
var _room_controller: Object = null
var _grid: DungeonGrid = null
var _player: Node = null
var _fought_rooms: Dictionary = {}
## cell -> {"kind": RoomReward.Kind, "amount": int}
var _drops: Dictionary = {}
var _drop_nodes: Dictionary = {}
var _room_locked_callback: Callable = Callable()
var _room_cleared_callback: Callable = Callable()


class DropVisual:
	extends Node2D

	var cell: Vector2i = Vector2i.ZERO
	var kind: int = 0
	var item_id: String = ""
	var bob_offset_y: float = 0.0
	var owner_manager: Node = null

	func configure(p_cell: Vector2i, p_kind: int, p_item_id: String, p_manager: Node) -> void:
		cell = p_cell
		kind = p_kind
		item_id = p_item_id
		owner_manager = p_manager
		var cell_size := float(DungeonGrid.CELL_SIZE)
		# Keep drops 1px behind an actor on the exact same tile while preserving visual position.
		position = Vector2(cell) * cell_size + Vector2(cell_size * 0.5, cell_size * 0.5 - 1.0)
		queue_redraw()

	func _draw() -> void:
		var center := Vector2(0.0, 1.0)
		if kind == RoomReward.Kind.EQUIPMENT:
			if owner_manager != null:
				owner_manager.call("_draw_equipment_on", self, center, item_id)
			return
		var texture := Atlas.get_texture()
		var region := RoomReward.sprite_region(kind, item_id)
		var size := region.size * 2.0
		var top_left := center - size * 0.5
		if kind == RoomReward.Kind.POTION:
			top_left.y += bob_offset_y
		if texture != null:
			draw_texture_rect_region(texture, Rect2(top_left, size), region)
		else:
			var colour := Color.GOLD if kind == RoomReward.Kind.COIN else Color.CRIMSON
			draw_circle(top_left + size * 0.5, size.x * 0.4, colour)


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	y_sort_enabled = true


## Starts a new run. Call after Main builds the run's RoomController.
## [param keep_coins]: next floor of the same run (coins carry over).
func setup(run_seed: int, room_controller: Object, grid: DungeonGrid, player: Node, keep_coins: bool = false, shop_rooms: bool = false, equipment: bool = true, level_run: bool = false) -> void:
	_run_seed = run_seed
	_shop_rooms = shop_rooms
	_level_run = level_run
	_equipment = equipment
	_coin_rooms.clear()
	for flight in _coin_flights:
		if is_instance_valid(flight):
			flight.free()
	_coin_flights.clear()
	_potion_bob_phase = 0.0
	_disconnect_room_controller()
	_room_controller = room_controller
	_grid = grid
	_fought_rooms.clear()
	_drops.clear()
	if not keep_coins:
		coins = 0
	coins_changed.emit(coins)
	if _player != player:
		if _player != null and _player.moved.is_connected(_on_player_moved):
			_player.moved.disconnect(_on_player_moved)
		_player = player
		if _player != null:
			_player.moved.connect(_on_player_moved)
	if room_controller != null:
		_room_locked_callback = _on_room_locked.bind(room_controller.get_instance_id())
		_room_cleared_callback = _on_room_cleared.bind(room_controller.get_instance_id())
		room_controller.room_locked.connect(_room_locked_callback)
		room_controller.room_cleared.connect(_room_cleared_callback)
	_sync_drop_nodes()
	queue_redraw()


func _disconnect_room_controller() -> void:
	if not is_instance_valid(_room_controller):
		_room_locked_callback = Callable()
		_room_cleared_callback = Callable()
		return
	if _room_controller.has_signal("room_locked") \
			and not _room_locked_callback.is_null() \
			and _room_controller.room_locked.is_connected(_room_locked_callback):
		_room_controller.room_locked.disconnect(_room_locked_callback)
	if _room_controller.has_signal("room_cleared") \
			and not _room_cleared_callback.is_null() \
			and _room_controller.room_cleared.is_connected(_room_cleared_callback):
		_room_controller.room_cleared.disconnect(_room_cleared_callback)
	_room_locked_callback = Callable()
	_room_cleared_callback = Callable()


## Adds coins from outside a room drop (e.g. a Treasure Room "Coin Pouch").
func add_coins(amount: int) -> void:
	if amount <= 0:
		return
	coins += amount
	coins_changed.emit(coins)


## An optional synchronous grant must succeed before payment. Guard against
## reentrant spends from inventory or health signals during that grant.
func spend_coins(amount: int, grant: Callable = Callable()) -> bool:
	if _spending_coins or amount <= 0 or coins < amount:
		return false
	_spending_coins = true
	if grant.is_valid() and not bool(grant.call()):
		_spending_coins = false
		return false
	coins -= amount
	coins_changed.emit(coins)
	_spending_coins = false
	return true


func get_boss_coin_bonus() -> int:
	return RoomReward.LEVEL_RUN_BOSS_COIN_BONUS if _level_run else 0


func drop_boss_coins(cell: Vector2i, last_floor: bool) -> void:
	if not _shop_rooms:
		return
	if not last_floor:
		drop_loot(cell, {"kind": RoomReward.Kind.COIN, "amount": RoomReward.BOSS_COINS + get_boss_coin_bonus()})
	_queue_coin_room(_room_controller.room_at(cell))


## [param loot_index] is Enemy.loot_index.
func drop_enemy_loot(cell: Vector2i, archetype: Enemy.Archetype, eligible: bool, loot_index: int) -> void:
	if not _shop_rooms:
		try_drop_potion(cell, RoomReward.ENEMY_POTION_CHANCE, loot_index)
	elif eligible:
		var coin_chance := RoomReward.LEVEL_RUN_ENEMY_COIN_CHANCE if _level_run else RoomReward.ENEMY_COIN_CHANCE
		for drop in RoomReward.enemy_reward(_run_seed, loot_index, archetype, coin_chance):
			drop_loot(cell, drop)


func try_drop_crate_potion(cell: Vector2i) -> void:
	var chance := RoomReward.SHOP_CRATE_POTION_CHANCE if _shop_rooms else RoomReward.CRATE_POTION_CHANCE
	var crate_index := cell.y * _grid.width + cell.x
	var healing_dropped := try_drop_potion(cell, chance, crate_index)
	if not _shop_rooms:
		return
	if not healing_dropped:
		var item_id := RoomReward.roll_crate_flask(_run_seed, crate_index)
		if not item_id.is_empty():
			drop_loot(cell, {"kind": RoomReward.Kind.POTION, "amount": 1, "item_id": item_id})


func _queue_coin_room(room_index: int) -> void:
	if room_index >= 0 and not _coin_rooms.has(room_index):
		_coin_rooms.append(room_index)


## Resolve after gameplay in the tick, so lethal damage takes precedence.
func collect_cleared_room_coins() -> void:
	if _coin_rooms.is_empty():
		return
	var rooms := _coin_rooms.duplicate()
	_coin_rooms.clear()
	if not is_instance_valid(_player) or not _player.is_alive():
		return
	var amount := 0
	for cell in _drops.keys():
		if _drops[cell]["kind"] != RoomReward.Kind.COIN or not rooms.has(_room_controller.room_at(cell)):
			continue
		amount += int(_drops[cell]["amount"])
		_drops.erase(cell)
		_fly_coin(cell)
	if amount > 0:
		add_coins(amount)
		coins_earned.emit(amount)
		pickup_collected.emit(RoomReward.Kind.COIN, amount)
		_sync_drop_nodes()


## The flight is purely visual; it cannot grant coins or affect replay.
func _fly_coin(cell: Vector2i) -> void:
	var node: Node2D = _drop_nodes.get(cell)
	if not is_instance_valid(node):
		return
	_drop_nodes.erase(cell)
	_coin_flights.append(node)
	var origin := node.position
	var tween := node.create_tween()
	tween.tween_method(func(progress: float) -> void:
		node.position = origin.lerp(_player.position, progress)
	, 0.0, 1.0, 0.3).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.tween_callback(func() -> void:
		_coin_flights.erase(node)
		node.queue_free()
	)


## Copy of the drops on the floor: cell -> {"kind", "amount"}.
func get_drops() -> Dictionary:
	return _drops.duplicate(true)


func _on_room_locked(room_index: int, controller_id: int) -> void:
	if _room_controller != null and controller_id == _room_controller.get_instance_id():
		_fought_rooms[room_index] = true


func _on_room_cleared(room_index: int, controller_id: int) -> void:
	if _room_controller == null or controller_id != _room_controller.get_instance_id() or not _fought_rooms.has(room_index):
		return
	_fought_rooms.erase(room_index)
	if _shop_rooms:
		_queue_coin_room(room_index)
	if _room_controller.room_types[room_index] == RoomTypes.Type.BOSS:
		return
	var drops: Array = RoomReward.room_reward(_run_seed, room_index, _shop_rooms)
	if _level_run:
		drops[0]["amount"] += RoomReward.LEVEL_RUN_ROOM_COIN_BONUS
	if not _equipment:
		drops = drops.filter(func(drop: Dictionary) -> bool: return drop["kind"] != RoomReward.Kind.EQUIPMENT)
	var cells := RoomReward.drop_cells(
		_room_controller.get_room_rect(room_index), drops.size(), _is_free_drop_cell)
	var placed: Array = []
	for i in cells.size():
		_drops[cells[i]] = drops[i]
		var entry: Dictionary = drops[i].duplicate()
		entry["cell"] = cells[i]
		placed.append(entry)
	rewards_dropped.emit(room_index, placed)
	_sync_drop_nodes()
	queue_redraw()


## [param event_index] names the enemy or crate; see RoomReward.
func try_drop_potion(cell: Vector2i, chance: int, event_index: int = 0) -> bool:
	if not RoomReward.rolls_potion(_run_seed, event_index, chance):
		return false
	drop_loot(cell, {"kind": RoomReward.Kind.POTION, "amount": 1})
	return true


## Puts a drop on the event cell, or the nearest clear cell when blocked.
## The player collects it on entry to the cell, like a room-clear reward.
func drop_loot(cell: Vector2i, drop: Dictionary) -> void:
	if _grid == null:
		return
	if not _grid.is_walkable(cell) or _drops.has(cell):
		var bounds := Rect2i(0, 0, _grid.width, _grid.height)
		if _room_controller != null and (_shop_rooms or ("has_variable_shapes" in _room_controller and _room_controller.has_variable_shapes)):
			var room_index: int = _room_controller.room_at(cell)
			if room_index >= 0:
				bounds = _room_controller.get_room_rect(room_index)
		var cells := RoomReward.drop_cells(bounds, 1, _is_free_drop_cell, cell)
		if cells.is_empty():
			return
		cell = cells[0]
	_drops[cell] = drop.duplicate()
	_sync_drop_nodes()
	queue_redraw()


func _is_free_drop_cell(cell: Vector2i) -> bool:
	if _grid == null or not _grid.is_walkable(cell) or _drops.has(cell):
		return false
	return _player == null or cell != _player.cell


func _on_player_moved(cell: Vector2i) -> void:
	if not _drops.has(cell):
		return
	var drop: Dictionary = _drops[cell]
	var kind: int = drop["kind"]
	var amount: int = drop["amount"]
	if kind == RoomReward.Kind.COIN:
		coins += amount
		coins_changed.emit(coins)
		coins_earned.emit(amount)
	elif kind == RoomReward.Kind.EQUIPMENT:
		# A full Inventory leaves the piece on the floor to come back for.
		var item_id: String = drop["item_id"]
		if inventory_manager == null or not inventory_manager.add_item(item_id, 1):
			return
		equipment_collected.emit(item_id)
	elif kind == RoomReward.Kind.POTION:
		var item_id: String = drop.get("item_id", TreasureLoot.HEALING_POTION_ID)
		if inventory_manager == null or not inventory_manager.add_item(item_id, amount):
			potion_pickup_blocked.emit()
			return
		potion_collected.emit(item_id)
	else:
		# Healing stays on the floor while HP is full, so it is not wasted.
		if _player.get_current_hp() >= _player.get_max_hp():
			return
		_player.heal(amount)
	_drops.erase(cell)
	pickup_collected.emit(kind, amount)
	_sync_drop_nodes()
	queue_redraw()


func _process(delta: float) -> void:
	var has_potion := false
	for drop in _drops.values():
		if drop["kind"] == RoomReward.Kind.POTION:
			has_potion = true
			break
	if has_potion:
		_potion_bob_phase = fposmod(_potion_bob_phase + delta * 6.0, TAU)
	_sync_drop_nodes()
	if has_potion:
		queue_redraw()


func is_drop_visible(cell: Vector2i, kind: int) -> bool:
	return _is_drop_visible(cell, kind)


func get_drop_nodes() -> Array[Node2D]:
	_sync_drop_nodes()
	var nodes: Array[Node2D] = []
	for cell in _drop_nodes:
		var node: Variant = _drop_nodes[cell]
		if node != null and is_instance_valid(node) and (node as Node2D).visible:
			nodes.append(node as Node2D)
	nodes.sort_custom(func(a: Node2D, b: Node2D) -> bool:
		return a.position.y < b.position.y or (is_equal_approx(a.position.y, b.position.y) and a.position.x < b.position.x))
	return nodes


func _sync_drop_nodes() -> void:
	for existing_cell in _drop_nodes.keys():
		if not _drops.has(existing_cell):
			var old_node: Node2D = _drop_nodes[existing_cell]
			_drop_nodes.erase(existing_cell)
			if is_instance_valid(old_node):
				if old_node.get_parent() == self:
					remove_child(old_node)
				old_node.queue_free()
	var bob_y := roundf(-2.0 + 2.0 * sin(_potion_bob_phase))
	for cell in _drops:
		var drop: Dictionary = _drops[cell]
		var kind: int = int(drop.get("kind", 0))
		var item_id := String(drop.get("item_id", ""))
		var node: DropVisual = _drop_nodes.get(cell, null)
		if node == null or not is_instance_valid(node):
			node = DropVisual.new()
			node.name = "Drop_%d_%d" % [cell.x, cell.y]
			add_child(node)
			_drop_nodes[cell] = node
			node.configure(cell, kind, item_id, self)
		elif node.kind != kind or node.item_id != item_id:
			node.configure(cell, kind, item_id, self)
		node.visible = _is_drop_visible(cell, kind)
		if kind == RoomReward.Kind.POTION and not is_equal_approx(node.bob_offset_y, bob_y):
			node.bob_offset_y = bob_y
			node.queue_redraw()


func _is_drop_visible(cell: Vector2i, kind: int) -> bool:
	if is_cell_visible.is_valid() and _room_controller != null:
		var room_index: int = _room_controller.room_at(cell)
		if room_index != -1:
			return _room_controller.has_visited_room(room_index)
	return kind != RoomReward.Kind.POTION or not is_cell_visible.is_valid() or is_cell_visible.call(cell)


func _draw() -> void:
	pass


## No helmet or armour sprite exists in DungeonTileset II, so draw a simple one.
func _draw_equipment(center: Vector2, item_id: String) -> void:
	_draw_equipment_on(self, center, item_id)


func _draw_equipment_on(canvas: CanvasItem, center: Vector2, item_id: String) -> void:
	var item := EquipmentRewards.find(item_id)
	var metal := item_id.begins_with("iron") or item_id.begins_with("chain")
	var colour := Color(0.75, 0.78, 0.85) if metal else Color(0.62, 0.40, 0.22)
	var outline := Color(0.1, 0.08, 0.08)
	if item.get("slot", "") == "helmet":
		canvas.draw_circle(center + Vector2(0, 2), 9.0, outline)
		canvas.draw_circle(center + Vector2(0, 2), 7.5, colour)
		canvas.draw_rect(Rect2(center + Vector2(-10, 3), Vector2(20, 7)), outline)
		canvas.draw_rect(Rect2(center + Vector2(-8.5, 4), Vector2(17, 5)), colour)
	else:
		var body := PackedVector2Array([
			center + Vector2(-10, -8), center + Vector2(-4, -10), center + Vector2(0, -6),
			center + Vector2(4, -10), center + Vector2(10, -8), center + Vector2(8, 10),
			center + Vector2(-8, 10)])
		canvas.draw_colored_polygon(body, colour)
		canvas.draw_polyline(body + PackedVector2Array([body[0]]), outline, 1.5)
