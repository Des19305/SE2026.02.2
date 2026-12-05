extends Node2D
class_name Main

const RunManagerScript := preload("res://scripts/run_management/run_manager.gd")
const ItemDatabaseScript := preload("res://scripts/inventory/item_database.gd")
const InventoryManagerScript := preload("res://scripts/inventory/inventory_manager.gd")
const EquipmentManagerScript := preload("res://scripts/inventory/equipment_manager.gd")
const CombatManagerScript := preload("res://scripts/combat/combat_manager.gd")
const CombatDummyScript := preload("res://scripts/combat/combat_dummy.gd")
const EnemyScript := preload("res://scenes/enemies/enemy.gd")
const PoisonPoolScript := preload("res://scenes/enemies/poison_pool.gd")
const PlayerScript := preload("res://scenes/player/player.gd")
const PlayerRunResetScript := preload(
	"res://scripts/run_management/player_run_reset.gd"
)
const HUDScene := preload("res://scenes/hud/hud.tscn")
const DungeonGridScript := preload("res://scenes/dungeon/dungeon_grid.gd")
const DungeonRendererScript := preload(
	"res://scenes/dungeon/dungeon_renderer.gd"
)
const InventoryUIScene := preload("res://scenes/ui/inventory_ui.tscn")
const HotbarUIScene := preload("res://scenes/ui/hotbar_ui.tscn")

var run_manager
var item_database: ItemDatabase
var player: Player
var combat_manager
var _combat_targets_by_cell: Dictionary = {}
var _combat_group: Array = []
var _combat_end_timer: float = 0.0
var _combat_end_countdown_active: bool = false
var _clearing_combat_targets: bool = false
var inventory_manager: InventoryManager
var equipment_manager: EquipmentManager
var player_run_reset: PlayerRunReset
var hud
var dungeon_grid: DungeonGrid
var dungeon_renderer: DungeonRenderer
var dungeon_camera: Camera2D
var inventory_ui
var hotbar_ui
var ui_layer: CanvasLayer
var _player_defeat_handled := false
## Folder for run records. Set it before the node enters the tree (tests use a
## temporary folder); _ready() passes it to RunManager before the first run.
var records_dir := "user://runs"

## Screen height kept free for the hotbar at the bottom (see hotbar_ui.tscn).
const HOTBAR_RESERVED_HEIGHT := 115.0
const COMBAT_END_GRACE_PERIOD: float = 3.0
const SPAWN_RNG_SALT: int = 104729

const STARTUP_RUN_CONFIG := {
	"width": 50,
	"height": 50,
	"min_rooms": 8,
	"max_rooms": 12,
	"min_room_size": 5,
	"max_room_size": 10,
}


func _ready() -> void:
	run_manager = RunManagerScript.new()
	run_manager.records_dir = records_dir
	add_child(run_manager)

	item_database = ItemDatabaseScript.new()

	dungeon_renderer = DungeonRendererScript.new()
	add_child(dungeon_renderer)

	dungeon_camera = Camera2D.new()
	add_child(dungeon_camera)
	dungeon_camera.make_current()

	player = PlayerScript.new()
	dungeon_renderer.add_child(player)

	combat_manager = CombatManagerScript.new()
	add_child(combat_manager)
	player.setup_combat(combat_manager, _get_attack_target_at_cell)

	inventory_manager = InventoryManagerScript.new(item_database, run_manager)
	equipment_manager = EquipmentManagerScript.new(
		item_database,
		inventory_manager,
		run_manager,
		player
	)
	player_run_reset = PlayerRunResetScript.new(player, run_manager)
	hud = HUDScene.instantiate()
	add_child(hud)
	if hud is HUD:
		hud.setup(
			player,
			equipment_manager,
			inventory_manager,
			run_manager,
			combat_manager
		)

	run_manager.run_started.connect(_on_run_started)
	run_manager.run_ended.connect(_on_run_ended)
	player.died.connect(_on_player_died)

	ui_layer = CanvasLayer.new()
	ui_layer.name = "InventoryAndHotbarUI"
	add_child(ui_layer)

	inventory_ui = InventoryUIScene.instantiate()
	ui_layer.add_child(inventory_ui)
	inventory_ui.setup(inventory_manager, item_database, player, equipment_manager)

	hotbar_ui = HotbarUIScene.instantiate()
	ui_layer.add_child(hotbar_ui)
	hotbar_ui.setup(inventory_manager, item_database, player)
	inventory_ui.set_hotbar_ui(hotbar_ui)

	start_run(42, STARTUP_RUN_CONFIG)


## Opens the Inventory with E while the game runs. InventoryUI only processes
## input while the tree is paused (PROCESS_MODE_WHEN_PAUSED), so it handles the
## closing E itself and this handler handles the opening one.
func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey):
		return

	var key_event := event as InputEventKey
	if not key_event.pressed or key_event.echo:
		return
	if key_event.keycode == KEY_E:
		if inventory_ui == null:
			return
		get_viewport().set_input_as_handled()
		inventory_ui.toggle_inventory()
	elif key_event.keycode == KEY_T:
		get_viewport().set_input_as_handled()
		toggle_test_target_in_front()


func _process(delta: float) -> void:
	advance_combat_timer(delta)


func advance_combat_timer(delta: float) -> void:
	if not _combat_end_countdown_active:
		return
	_combat_end_timer -= delta
	if _combat_end_timer <= 0.0:
		_combat_end_countdown_active = false
		_combat_end_timer = 0.0
		if player != null:
			player.end_combat()


func _on_run_started(run_seed: int, dungeon: Dictionary) -> void:
	var conversion: Dictionary = DungeonGridScript.from_dungeon(dungeon)
	if not conversion["ok"]:
		return

	var new_grid: DungeonGrid = conversion["grid"]
	var player_setup: Dictionary = player.setup(new_grid)
	if not player_setup["ok"]:
		return

	_player_defeat_handled = false
	_reset_combat_state()
	dungeon_grid = new_grid
	dungeon_renderer.setup(new_grid)
	_frame_camera(new_grid)
	spawn_dungeon_enemies(run_seed, dungeon)


func _on_run_ended(_won: bool, _reason: String) -> void:
	_reset_combat_state()


func _on_player_died(_source: Node) -> void:
	if _player_defeat_handled:
		return
	_player_defeat_handled = true
	if run_manager == null:
		return
	run_manager.end_run(false, "player died")


func _frame_camera(grid: DungeonGrid) -> void:
	if dungeon_camera == null:
		return

	var dungeon_width: float = grid.width * DungeonGrid.CELL_SIZE
	var dungeon_height: float = grid.height * DungeonGrid.CELL_SIZE
	var viewport_size: Vector2 = get_viewport().get_visible_rect().size
	var padding := 1.10
	# The hotbar covers the bottom of the screen. The camera stays centred on the
	# dungeon, so the same band is kept free at the top and the bottom.
	var usable_height := maxf(viewport_size.y - 2.0 * HOTBAR_RESERVED_HEIGHT, 1.0)
	var scale_x := viewport_size.x / (dungeon_width * padding)
	var scale_y := usable_height / (dungeon_height * padding)
	var zoom_scale := minf(scale_x, scale_y)
	zoom_scale = maxf(zoom_scale, 0.01)

	dungeon_camera.position = Vector2(
		dungeon_width * 0.5,
		dungeon_height * 0.5
	)
	dungeon_camera.zoom = Vector2(zoom_scale, zoom_scale)


func start_run(run_seed: int, config: Dictionary) -> Dictionary:
	if run_manager == null:
		return {"ok": false, "error": "Production composition is not ready"}
	return run_manager.start_new_run(run_seed, config)


func replay_last_run() -> Dictionary:
	if run_manager == null:
		return {"ok": false, "error": "Production composition is not ready"}
	return run_manager.replay_last_run()


func register_item_definition(definition: ItemData) -> Dictionary:
	if item_database == null:
		return {"ok": false, "error": "Production composition is not ready"}
	return item_database.register_definition(definition)


func _get_attack_target_at_cell(target_cell: Vector2i) -> Node:
	var target: Variant = _combat_targets_by_cell.get(target_cell, null)
	if target != null and is_instance_valid(target):
		return target
	return null


func get_combat_group() -> Array:
	return _combat_group.duplicate()


func is_combat_end_countdown_active() -> bool:
	return _combat_end_countdown_active


func get_combat_end_timer() -> float:
	return _combat_end_timer


func _is_cell_occupied_for_enemy(target_cell: Vector2i) -> bool:
	return _get_attack_target_at_cell(target_cell) != null


func spawn_enemy(
	target_cell: Vector2i,
	initial_hp: int = EnemyScript.DEFAULT_MAX_HP
) -> Dictionary:
	return _spawn_enemy_for_archetype(
		target_cell,
		initial_hp,
		EnemyScript.Archetype.CRAWLER
	)


func _spawn_enemy_for_archetype(
	target_cell: Vector2i,
	initial_hp: int,
	archetype: EnemyScript.Archetype
) -> Dictionary:
	if dungeon_grid == null or dungeon_renderer == null:
		return {
			"ok": false,
			"error": "Production composition is not ready",
			"enemy": null,
		}
	if player != null and target_cell == player.cell:
		return {
			"ok": false,
			"error": "cell_occupied_by_player",
			"enemy": null,
		}
	if _get_attack_target_at_cell(target_cell) != null:
		return {
			"ok": false,
			"error": "cell_already_occupied",
			"enemy": null,
		}

	var enemy := EnemyScript.new()
	var setup_result: Dictionary = enemy.setup(dungeon_grid, target_cell, initial_hp)
	if not setup_result.get("ok", false):
		enemy.free()
		return {
			"ok": false,
			"error": str(setup_result.get("error", "Enemy setup failed")),
			"enemy": null,
		}

	enemy._set_archetype(archetype)
	enemy.died.connect(_on_combat_target_died.bind(target_cell, enemy))
	enemy.aggro_entered.connect(_on_enemy_aggro_entered)
	enemy.moved.connect(_on_enemy_moved.bind(enemy))
	enemy.tree_exiting.connect(_on_combat_target_tree_exiting.bind(enemy))
	enemy.setup_ai(player, combat_manager, _is_cell_occupied_for_enemy)
	_combat_targets_by_cell[target_cell] = enemy
	dungeon_renderer.add_child(enemy)
	return {
		"ok": true,
		"error": "",
		"enemy": enemy,
	}


func spawn_dungeon_enemies(dungeon_seed: int, dungeon: Dictionary) -> Array:
	var spawned: Array = []
	if dungeon_grid == null or dungeon_renderer == null:
		return spawned

	var rooms_var: Variant = dungeon.get("rooms", [])
	if not (rooms_var is Array):
		return spawned

	var start_cell: Vector2i = dungeon.get("start_cell", dungeon_grid.start_cell)
	var boss_cell: Vector2i = dungeon.get("boss_cell", Vector2i(-1, -1))
	var position_rng := RandomNumberGenerator.new()
	position_rng.seed = dungeon_seed + SPAWN_RNG_SALT
	var type_rng := RandomNumberGenerator.new()
	type_rng.seed = dungeon_seed + SPAWN_RNG_SALT * 2
	var boss_adjacent_rooms: Dictionary = _find_boss_adjacent_room_indices(
		rooms_var,
		dungeon.get("tiles", []),
		boss_cell
	)

	for room_index in rooms_var.size():
		var room: Variant = rooms_var[room_index]
		if not (room is Dictionary):
			continue
		if typeof(room.get("position")) != TYPE_VECTOR2I or typeof(room.get("size")) != TYPE_VECTOR2I:
			continue
		var rect := Rect2i(room["position"], room["size"])
		if rect.has_point(start_cell) or rect.has_point(boss_cell):
			continue

		var target_count: int = _roll_room_enemy_count(rect.size, position_rng)
		var candidates: Array[Vector2i] = []
		for y in range(rect.position.y, rect.end.y):
			for x in range(rect.position.x, rect.end.x):
				var candidate := Vector2i(x, y)
				if not dungeon_grid.is_walkable(candidate):
					continue
				if player != null and candidate == player.cell:
					continue
				if _get_attack_target_at_cell(candidate) != null:
					continue
				candidates.append(candidate)

		for i in range(candidates.size() - 1, 0, -1):
			var j: int = position_rng.randi_range(0, i)
			var tmp: Vector2i = candidates[i]
			candidates[i] = candidates[j]
			candidates[j] = tmp

		var count: int = mini(target_count, candidates.size())
		for idx in count:
			var archetype: EnemyScript.Archetype = _roll_enemy_archetype(type_rng)
			var boss_adjacent: bool = boss_adjacent_rooms.has(room_index)
			var initial_hp: int = _get_archetype_initial_hp(
				archetype,
				boss_adjacent
			)
			var res: Dictionary = _spawn_enemy_for_archetype(
				candidates[idx],
				initial_hp,
				archetype
			)
			if res.get("ok", false) and res.get("enemy") != null:
				var enemy: Enemy = res["enemy"]
				if boss_adjacent:
					enemy._damage_multiplier = 1.25
					enemy._pool_damage_multiplier = 1.25
				spawned.append(enemy)

	return spawned


func _roll_room_enemy_count(room_size: Vector2i, rng: RandomNumberGenerator) -> int:
	var area: int = room_size.x * room_size.y
	if area <= 36:
		return rng.randi_range(2, 3)
	if area <= 64:
		return rng.randi_range(3, 4)
	return rng.randi_range(4, 5)


func _find_boss_adjacent_room_indices(
	rooms: Array,
	tiles: Array,
	boss_cell: Vector2i
) -> Dictionary:
	var adjacent: Dictionary = {}
	var room_rects: Array[Rect2i] = []
	var boss_index: int = -1
	for i in rooms.size():
		var room: Variant = rooms[i]
		if not (room is Dictionary):
			room_rects.append(Rect2i())
			continue
		var rect := Rect2i(
			room.get("position", Vector2i.ZERO),
			room.get("size", Vector2i.ZERO)
		)
		room_rects.append(rect)
		if rect.has_point(boss_cell):
			boss_index = i

	if boss_index == -1:
		return adjacent

	var boss_rect: Rect2i = room_rects[boss_index]
	for candidate_index in rooms.size():
		if candidate_index == boss_index:
			continue
		var candidate_rect: Rect2i = room_rects[candidate_index]
		if _rooms_share_edge(boss_rect, candidate_rect) \
				or _rooms_connected_by_direct_path(
					boss_rect,
					candidate_rect,
					room_rects,
					boss_index,
					candidate_index,
					tiles
				):
			adjacent[candidate_index] = true
	return adjacent


func _rooms_share_edge(a: Rect2i, b: Rect2i) -> bool:
	var horizontal: bool = (
		a.position.x == b.end.x
		or b.position.x == a.end.x
	) and (
		a.position.y < b.end.y
		and b.position.y < a.end.y
	)
	var vertical: bool = (
		a.position.y == b.end.y
		or b.position.y == a.end.y
	) and (
		a.position.x < b.end.x
		and b.position.x < a.end.x
	)
	return horizontal or vertical


func _rooms_connected_by_direct_path(
	boss_rect: Rect2i,
	candidate_rect: Rect2i,
	room_rects: Array[Rect2i],
	boss_index: int,
	candidate_index: int,
	tiles: Array
) -> bool:
	var boss_center: Vector2i = boss_rect.position + boss_rect.size / 2
	var queue: Array[Dictionary] = [{"cell": boss_center, "bad": false}]
	var head: int = 0
	var visited_good: Dictionary = {}
	var visited_bad: Dictionary = {}

	while head < queue.size():
		var state: Dictionary = queue[head]
		head += 1
		var cell: Vector2i = state["cell"]
		var bad: bool = bool(state["bad"])
		if bad:
			if visited_bad.has(cell):
				continue
			visited_bad[cell] = true
		else:
			if visited_good.has(cell):
				continue
			visited_good[cell] = true

		if candidate_rect.has_point(cell) and cell != boss_center:
			if not bad:
				return true

		for step in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
			var next_cell: Vector2i = cell + step
			if next_cell.y < 0 or next_cell.y >= tiles.size():
				continue
			if next_cell.x < 0 or next_cell.x >= tiles[next_cell.y].size():
				continue
			if tiles[next_cell.y][next_cell.x] != DungeonGrid.FLOOR:
				continue
			if candidate_rect.has_point(next_cell) and not bad:
				return true

			var next_bad: bool = bad
			if not candidate_rect.has_point(next_cell) \
					and not boss_rect.has_point(next_cell):
				for i in room_rects.size():
					if i == boss_index or i == candidate_index:
						continue
					if room_rects[i].has_point(next_cell):
						next_bad = true
						break
			queue.append({"cell": next_cell, "bad": next_bad})
	return false


func _roll_enemy_archetype(rng: RandomNumberGenerator) -> EnemyScript.Archetype:
	match rng.randi_range(0, 4):
		0:
			return EnemyScript.Archetype.CRAWLER
		1:
			return EnemyScript.Archetype.SPITTER
		2:
			return EnemyScript.Archetype.RUSHER
		3:
			return EnemyScript.Archetype.POISON_SLIME
		_:
			return EnemyScript.Archetype.EXPLODER


func _get_archetype_initial_hp(
	archetype: EnemyScript.Archetype,
	boss_adjacent: bool = false
) -> int:
	var base_hp: int
	match archetype:
		EnemyScript.Archetype.SPITTER:
			base_hp = 2
		EnemyScript.Archetype.RUSHER:
			base_hp = 4
		_:
			base_hp = EnemyScript.DEFAULT_MAX_HP
	if boss_adjacent:
		return int(floor(float(base_hp) * 1.25))
	return base_hp


func spawn_test_target(target_cell: Vector2i, initial_hp: int = 30) -> Node:
	if dungeon_grid == null or not dungeon_grid.is_walkable(target_cell):
		return null
	if _get_attack_target_at_cell(target_cell) != null:
		return null
	var dummy := CombatDummyScript.new()
	dungeon_renderer.add_child(dummy)
	dummy.setup(target_cell, dungeon_grid, initial_hp)
	_combat_targets_by_cell[target_cell] = dummy
	dummy.died.connect(_on_combat_target_died.bind(target_cell, dummy))
	return dummy


func toggle_test_target_in_front() -> Node:
	if player == null:
		return null
	var target_cell: Vector2i = player.cell + player.facing_direction
	var existing: Node = _get_attack_target_at_cell(target_cell)
	if existing != null:
		_combat_targets_by_cell.erase(target_cell)
		existing.queue_free()
		return null
	return spawn_test_target(target_cell)


func _on_enemy_moved(old_cell: Vector2i, new_cell: Vector2i, enemy: Node) -> void:
	if _combat_targets_by_cell.get(old_cell, null) == enemy:
		_combat_targets_by_cell.erase(old_cell)
	if is_instance_valid(enemy):
		_combat_targets_by_cell[new_cell] = enemy


func _on_enemy_aggro_entered(enemy: Node) -> void:
	if enemy == null or not is_instance_valid(enemy):
		return
	if enemy.has_method("is_alive") and not bool(enemy.is_alive()):
		return
	if not _combat_group.has(enemy):
		_combat_group.append(enemy)
	if _combat_end_countdown_active:
		_combat_end_countdown_active = false
		_combat_end_timer = 0.0
	if player != null and not player.is_in_combat():
		player.start_combat()


func _remove_from_combat_group(enemy: Node) -> void:
	var idx: int = _combat_group.find(enemy)
	if idx == -1:
		return
	_combat_group.remove_at(idx)
	if _combat_group.is_empty() and player != null and player.is_in_combat():
		_combat_end_countdown_active = true
		_combat_end_timer = COMBAT_END_GRACE_PERIOD


func _on_combat_target_died(_source: Node, target_cell: Vector2i, target: Node) -> void:
	var current_cell: Vector2i = target_cell
	if is_instance_valid(target) and target.has_method("get_cell"):
		current_cell = target.get_cell()
	if _combat_targets_by_cell.get(current_cell, null) == target:
		_combat_targets_by_cell.erase(current_cell)
	if _combat_targets_by_cell.get(target_cell, null) == target:
		_combat_targets_by_cell.erase(target_cell)
	_remove_from_combat_group(target)
	if is_instance_valid(target):
		target.queue_free()


func _on_combat_target_tree_exiting(target: Node) -> void:
	if _clearing_combat_targets:
		return
	if target != null and target.has_method("get_cell"):
		var current_cell: Vector2i = target.get_cell()
		if _combat_targets_by_cell.get(current_cell, null) == target:
			_combat_targets_by_cell.erase(current_cell)
	var stale_keys: Array = []
	for key in _combat_targets_by_cell:
		if _combat_targets_by_cell[key] == target:
			stale_keys.append(key)
	for key in stale_keys:
		_combat_targets_by_cell.erase(key)
	_remove_from_combat_group(target)


func _reset_combat_state() -> void:
	_combat_group.clear()
	_combat_end_countdown_active = false
	_combat_end_timer = 0.0
	_clear_combat_targets()
	_clear_poison_pools()
	if player != null:
		player.end_combat()


func _clear_poison_pools() -> void:
	if dungeon_renderer == null:
		return
	for child in dungeon_renderer.get_children():
		if child != null and is_instance_valid(child) \
				and child.has_method("clear_and_free"):
			child.clear_and_free()


func _clear_combat_targets() -> void:
	_clearing_combat_targets = true
	for target in _combat_targets_by_cell.values():
		if is_instance_valid(target):
			target.queue_free()
	_combat_targets_by_cell.clear()
	_clearing_combat_targets = false
