class_name PoisonPool
extends Node2D

const DAMAGE_PER_SECOND: int = 5
const POOL_DURATION: float = 5.0
const GROUP_NAME: StringName = &"poison_pools"

var grid: DungeonGrid = null
var center_cell: Vector2i = Vector2i.ZERO
var player: Node = null
var source_id: String = ""
var _remaining: float = POOL_DURATION
var _inside: bool = false
var _damage_elapsed: float = 0.0
var _damage_multiplier: float = 1.0
var _fixed_tick_managed: bool = false


func setup(
	new_grid: DungeonGrid,
	new_center_cell: Vector2i,
	new_player: Node,
	new_source_id: String,
	damage_multiplier: float = 1.0
) -> Dictionary:
	if new_grid == null:
		return {"ok": false, "error": "grid is null"}
	if not new_grid.in_bounds(new_center_cell):
		return {"ok": false, "error": "center cell is out of bounds"}
	if not new_grid.is_walkable(new_center_cell):
		return {"ok": false, "error": "center cell is not walkable"}
	if new_player == null or not is_instance_valid(new_player):
		return {"ok": false, "error": "player is invalid"}
	if new_source_id.is_empty():
		return {"ok": false, "error": "source_id is empty"}

	grid = new_grid
	center_cell = new_center_cell
	player = new_player
	source_id = new_source_id
	_damage_multiplier = damage_multiplier
	position = grid.cell_center(center_cell)
	queue_redraw()
	return {"ok": true, "error": ""}


func _enter_tree() -> void:
	add_to_group(GROUP_NAME)


func _exit_tree() -> void:
	# Whatever removes the pool (expiry, reset, parent freed), never leave its slow behind.
	_clear_slow()


func _process(delta: float) -> void:
	# Preserve direct-characterization behavior outside Main fixed-tick mode.
	if not _fixed_tick_managed:
		_step(delta)


func step_tick(delta: float) -> void:
	_fixed_tick_managed = true
	_step(delta)


func set_fixed_tick_managed(enabled: bool) -> void:
	_fixed_tick_managed = enabled


func _step(delta: float) -> void:
	if grid == null or player == null or not is_instance_valid(player):
		_clear_slow()
		queue_free()
		return

	_remaining = maxf(_remaining - delta, 0.0)
	var player_cell: Vector2i = Vector2i.ZERO
	if player.has_method("get_cell"):
		var value: Variant = player.get_cell()
		if value is Vector2i:
			player_cell = value
	else:
		var prop: Variant = player.get("cell")
		if prop is Vector2i:
			player_cell = prop

	var is_inside: bool = (
		absi(player_cell.x - center_cell.x) <= 1
		and absi(player_cell.y - center_cell.y) <= 1
	)

	if is_inside and not _inside:
		_inside = true
		_damage_elapsed = 0.0
		if player.has_method("set_movement_speed_multiplier"):
			player.set_movement_speed_multiplier(source_id, 0.7)
	elif not is_inside and _inside:
		_inside = false
		_damage_elapsed = 0.0
		_clear_slow()

	if _inside:
		_damage_elapsed += delta
		if _damage_elapsed >= 1.0:
			_damage_elapsed = fmod(_damage_elapsed, 1.0)
			if player.has_method("take_damage"):
				var damage: int = int(floor(float(DAMAGE_PER_SECOND) * _damage_multiplier))
				player.take_damage(damage, self)

	if _remaining <= 0.0:
		_clear_slow()
		queue_free()


func _clear_slow() -> void:
	if player != null and is_instance_valid(player):
		if player.has_method("clear_movement_slow"):
			player.clear_movement_slow(source_id)


func clear_and_free() -> void:
	_clear_slow()
	queue_free()


## Cells of the 3x3 area that are actually walkable; walls and closed doors are skipped.
func get_visible_cells() -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	if grid == null:
		return cells
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			var cell := center_cell + Vector2i(dx, dy)
			if grid.is_walkable(cell):
				cells.append(cell)
	return cells


func _draw() -> void:
	var cell_size := float(DungeonGrid.CELL_SIZE)
	for cell in get_visible_cells():
		var top_left := Vector2(cell - center_cell) * cell_size - Vector2.ONE * (cell_size * 0.5)
		draw_rect(
			Rect2(top_left, Vector2.ONE * cell_size),
			Color(0.45, 0.18, 0.62, 0.45)
		)
